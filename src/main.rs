use futures::stream::TryStreamExt;
use lofty::file::TaggedFileExt;
use lofty::read_from_path;
use lofty::tag::{Accessor, ItemKey};
use rspotify::model::{PlayableItem, PlaylistId};
use rspotify::prelude::*;
use rspotify::{AuthCodePkceSpotify, Credentials, OAuth, scopes};
use walkdir::WalkDir;

struct Track {
    artist: String,
    album: String,
    album_artist: String,
    disk: u32,
    track: Option<u32>,
    title: String,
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

#[tokio::main]
async fn main() {
    let mut tracks: Vec<Track> = Vec::new();

    for entry in WalkDir::new("Test") {
        match entry {
            Ok(file) => {
                if file
                    .path()
                    .extension()
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("mp3"))
                {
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
                                title: tag.title().unwrap_or_default().to_string(),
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

    for t in &tracks {
        println!(
            "{} | {} | {} | {:?} | {}",
            t.album_artist, t.album, t.disk, t.track, t.title
        );
        let key = make_key(&t.title);
    }

    for t in &tracks {
        println!(
            "{} | {} | {} | {:?} | {}",
            t.artist, t.album, t.disk, t.track, t.title
        );
        let key = make_key(&t.title);
    }

    let spotify = login().await;

    match spotify.current_user().await {
        Ok(user) => println!("Hi, {:?}", user.display_name),
        Err(error) => println!("Error: {}", error),
    }

    let mut playlists = spotify.current_user_playlists();

    while let Some(playlist) = playlists.try_next().await.unwrap() {
        println!("{}, {}", playlist.name, playlist.id)
    }

    let playlist_id = PlaylistId::from_id_or_uri("1gHZZE13jHz0VmMQjXOn7P").unwrap();
    let mut items = spotify.playlist_items(playlist_id.as_ref(), None, None);
    let mut current: Vec<String> = Vec::new();

    while let Some(item) = items.try_next().await.unwrap() {
        match item.item {
            Some(PlayableItem::Track(track)) => current.push(make_key(&track.name)),
            Some(PlayableItem::Episode(episode)) => current.push(make_key(&episode.name)),
            Some(PlayableItem::Unknown(value)) => {
                let name = value
                    .get("name")
                    .and_then(|name| name.as_str())
                    .unwrap_or_default();
                current.push(make_key(name))
            }
            None => current.push(String::new()),
        }
    }

    for (i, key) in current.iter().enumerate() {
        println!("In playlist: {}: {}", i, key);
    }

    let mut found = 0;

    for t in &tracks {
        let key = make_key(&t.title);
        if current.contains(&key) {
            found += 1;
        } else {
            println!("Не найден: {}", key);
        }
    }
    println! {"Найден: {} из {}", found, tracks.len()};

    let mut target = 0;
    let mut moves = 0;
    let apply = std::env::args().any(|arg| arg == "--apply");

    for t in &tracks {
        let key = make_key(&t.title);

        if let Some(offset) = current.iter().skip(target).position(|k| k == &key) {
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
                        println! {"Error {}", error};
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

    println! {"Permutations: {}", moves};
}
