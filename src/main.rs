mod edit;

use axum::extract::{DefaultBodyLimit, Path};
use axum::http::{StatusCode, header};
use axum::response::{Html, IntoResponse, Response};
use axum::routing::{get, post};
use axum::{Json, Router};
use futures::stream::TryStreamExt;
use lofty::file::{AudioFile, TaggedFileExt};
use lofty::read_from_path;
use lofty::tag::{Accessor, ItemKey};
use rspotify::model::{PlayableItem, PlaylistId};
use rspotify::prelude::*;
use rspotify::{AuthCodePkceSpotify, Credentials, OAuth, scopes};
use tower_http::services::ServeDir;
use walkdir::WalkDir;

#[derive(serde::Serialize)]
struct Track {
    artist: String,
    album: String,
    album_artist: String,
    disk: u32,
    track: Option<u32>,
    title: String,
    file: String,
    duration: i64,
    #[serde(skip)]
    old_title: Option<String>,
    genre: Option<String>,
    date: Option<String>,
    label: Option<String>,
    bitrate: Option<u32>,
    sample_rate: Option<u32>,
}

async fn login() -> AuthCodePkceSpotify {
    let creds = Credentials::new_pkce("34714384ea384ac9900d5503fb1263b4");
    let oauth = OAuth {
        redirect_uri: "http://127.0.0.1:3000/callback".to_string(),
        scopes: scopes!(
            "playlist-read-private",
            "playlist-modify-private",
            "playlist-modify-public"
        ),
        ..Default::default()
    };

    let mut spotify = AuthCodePkceSpotify::new(creds, oauth);
    let url = spotify.get_authorize_url(None).unwrap();
    spotify.prompt_for_token(&url).await.unwrap();
    spotify
}

fn make_key(title: &str) -> String {
    title.trim().to_lowercase()
}

fn scan_folder(path: &str) -> Vec<Track> {
    let mut tracks: Vec<Track> = Vec::new();

    for entry in WalkDir::new(path) {
        match entry {
            Ok(file) => {
                if file
                    .path()
                    .extension()
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("mp3"))
                {
                    // путь внутри папки, например "cartunez/14. fake news.mp3"
                    let name = file
                        .path()
                        .strip_prefix(path)
                        .unwrap()
                        .to_string_lossy()
                        .to_string();

                    match read_from_path(file.path()) {
                        Ok(tagged) => match tagged.first_tag() {
                            Some(tag) => tracks.push(Track {
                                artist: tag.artist().unwrap_or_default().to_string(),
                                album: tag.album().unwrap_or_default().to_string(),
                                album_artist: tag
                                    .get_string(ItemKey::AlbumArtist)
                                    .unwrap_or_default()
                                    .to_string(),
                                disk: tag.disk().unwrap_or(1),
                                track: tag.track(),
                                genre: tag.genre().map(|g| g.to_string()),
                                date: tag.date().map(|d| d.to_string()),
                                label: tag
                                    .get_string(ItemKey::Label)
                                    .or(tag.get_string(ItemKey::Publisher))
                                    .map(|l| l.to_string()),
                                bitrate: tagged.properties().audio_bitrate(),
                                sample_rate: tagged.properties().sample_rate(),
                                title: tag.title().unwrap_or_default().to_string(),
                                duration: tagged.properties().duration().as_millis() as i64,
                                old_title: edit::old_title(&name),
                                file: name.clone(),
                            }),
                            None => println!("No tags"),
                        },
                        Err(error) => println!("Error reading: {}", error),
                    }
                }
            }
            Err(error) => println!("Error: {}", error),
        }
    }
    tracks.sort_by_key(|t| (t.album_artist.clone(), t.album.clone(), t.disk, t.track));
    tracks
}

struct Entry {
    key: String,
    duration: i64,
}

fn same_song(entry: &Entry, t: &Track) -> bool {
    let old_title = t.old_title.as_deref().unwrap_or(&t.title);
    let same_title = entry.key == make_key(&t.title) || entry.key == make_key(old_title);
    same_title && (entry.duration - t.duration).abs() < 3000
}

async fn load_playlist(spotify: &AuthCodePkceSpotify, playlist_id: PlaylistId<'_>) -> Vec<Entry> {
    let mut items = spotify.playlist_items(playlist_id, None, None);
    let mut current: Vec<Entry> = Vec::new();

    while let Some(item) = items.try_next().await.unwrap() {
        match item.item {
            Some(PlayableItem::Track(track)) => current.push(Entry {
                key: make_key(&track.name),
                duration: track.duration.num_milliseconds(),
            }),
            Some(PlayableItem::Episode(episode)) => current.push(Entry {
                key: make_key(&episode.name),
                duration: episode.duration.num_milliseconds(),
            }),
            Some(PlayableItem::Unknown(value)) => {
                let name = value
                    .get("name")
                    .and_then(|name| name.as_str())
                    .unwrap_or_default();
                let duration = value
                    .get("duration_ms")
                    .and_then(|d| d.as_i64())
                    .unwrap_or_default();
                current.push(Entry {
                    key: make_key(name),
                    duration,
                })
            }
            None => current.push(Entry {
                key: String::new(),
                duration: 0,
            }),
        }
    }
    current
}

fn escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('"', "&quot;")
        .replace('\'', "&#39;")
}

const HEAD: &str = include_str!("head.html");

// Список песен для приложения на iPhone
async fn songs() -> Json<Vec<Track>> {
    Json(scan_folder("Test"))
}

async fn index() -> Html<String> {
    let tracks = scan_folder("Test");
    let mut page = String::from(HEAD);
    let mut album = String::new();

    for t in &tracks {
        if t.album != album {
            page.push_str(&format!(
                "<h2 data-file='{}'><img alt=''><span>{}</span></h2>",
                escape(&t.file),
                escape(&t.album)
            ));
            album = t.album.clone();
        }

        page.push_str(&format!(
            "<div class='song' data-file='{}' data-album='{}' onclick='pick(this)'>{}<div class='artist'>{}</div></div>",
            escape(&t.file),
            escape(&t.album),
            escape(&t.title),
            escape(&t.artist)
        ));
    }

    page.push_str("</body></html>");
    Html(page)
}

fn safe_path(file: &str) -> Option<&std::path::Path> {
    let file = std::path::Path::new(file);
    let safe = file
        .components()
        .all(|part| matches!(part, std::path::Component::Normal(_)));
    safe.then_some(file)
}

async fn cover(Path(file): Path<String>) -> Response {
    let Some(file) = safe_path(&file) else {
        return StatusCode::NOT_FOUND.into_response();
    };

    let Ok(tagged) = read_from_path(std::path::Path::new("Test").join(file)) else {
        return StatusCode::NOT_FOUND.into_response();
    };

    match tagged.first_tag().and_then(|tag| tag.pictures().first()) {
        Some(picture) => {
            let kind = picture.mime_type().map_or("image/jpeg", |m| m.as_str());
            (
                [
                    (header::CONTENT_TYPE, kind.to_string()),
                    (header::CACHE_CONTROL, "no-cache".to_string()),
                ],
                picture.data().to_vec(),
            )
                .into_response()
        }
        None => StatusCode::NOT_FOUND.into_response(),
    }
}

// Текст песни: файл .lrc рядом с mp3, а если его нет, текст из тегов
async fn lyrics(Path(file): Path<String>) -> Response {
    let Some(file) = safe_path(&file) else {
        return StatusCode::NOT_FOUND.into_response();
    };
    let song = std::path::Path::new("Test").join(file);

    if let Ok(text) = std::fs::read_to_string(song.with_extension("lrc")) {
        return text.into_response();
    }

    let Ok(tagged) = read_from_path(&song) else {
        return StatusCode::NOT_FOUND.into_response();
    };
    let text = tagged.first_tag().and_then(|tag| {
        tag.get_string(ItemKey::UnsyncLyrics)
            .or(tag.get_string(ItemKey::Lyrics))
    });
    match text {
        Some(text) => text.to_string().into_response(),
        None => StatusCode::NOT_FOUND.into_response(),
    }
}

fn local_ip() -> String {
    let socket = std::net::UdpSocket::bind("0.0.0.0:0").unwrap();
    socket.connect("1.1.1.1:80").unwrap();
    socket.local_addr().unwrap().ip().to_string()
}

async fn run_server() {
    let app = Router::new()
        .route("/", get(index))
        .route("/songs", get(songs))
        .route("/cover/{*file}", get(cover))
        .route("/lyrics/{*file}", get(lyrics))
        .route(
            "/edit",
            post(edit::edit).layer(DefaultBodyLimit::max(10 * 1024 * 1024)),
        )
        .nest_service("/music", ServeDir::new("Test"));
    let listener = tokio::net::TcpListener::bind("0.0.0.0:8080").await.unwrap();
    println!("Открой на телефоне: http://{}:8080", local_ip());
    axum::serve(listener, app).await.unwrap();
}

#[tokio::main]
async fn main() {
    if std::env::args().any(|arg| arg == "--web") {
        run_server().await;
        return;
    }

    let tracks = scan_folder("Test");

    for t in &tracks {
        println!(
            "{} | {} | {} | {:?} | {}",
            t.album_artist, t.album, t.disk, t.track, t.title
        );
    }

    let spotify = login().await;

    match spotify.current_user().await {
        Ok(user) => println!("Hi, {:?}", user.display_name),
        Err(error) => println!("Error: {}", error),
    }

    let playlist_id = PlaylistId::from_id_or_uri("1gHZZE13jHz0VmMQjXOn7P").unwrap();
    let mut current = load_playlist(&spotify, playlist_id.as_ref()).await;

    for (i, entry) in current.iter().enumerate() {
        println!("In playlist: {}: {}", i, entry.key);
    }

    let mut found = 0;

    for t in &tracks {
        let key = make_key(&t.title);
        if current.iter().any(|e| same_song(e, t)) {
            found += 1;
        } else {
            println!("Не найден: {}", key);
        }
    }
    println!("Найден: {} из {}", found, tracks.len());

    let mut target = 0;
    let mut moves = 0;
    let apply = std::env::args().any(|arg| arg == "--apply");

    for t in &tracks {
        let key = make_key(&t.title);

        if let Some(offset) = current.iter().skip(target).position(|e| same_song(e, t)) {
            let from = target + offset;

            if from != target {
                println!("{} -> {}: {}", from, target, key);
                if apply {
                    let result = spotify
                        .playlist_reorder_items(
                            playlist_id.as_ref(),
                            Some(from as i32),
                            Some(target as i32),
                            None,
                            None,
                        )
                        .await;

                    if let Err(error) = result {
                        println!("Error: {}", error);
                        break;
                    }
                }
                let moved = current.remove(from);
                current.insert(target, moved);
                moves += 1;
            }

            target += 1;
        }
    }

    println!("Permutations: {}", moves);
}