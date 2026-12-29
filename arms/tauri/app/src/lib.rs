//! The shell of the Tauri arm (plan row nl-tauri-shell): menu bar from `actions.json`, tray, port, the `lab` image scheme
//! and the commands the page calls, over `lab-core`. Runtime-free: `arms/tauri/cef` and `arms/tauri/wry` each add theirs.

pub mod actions;
pub mod board;
pub mod commands;
pub mod image;
#[cfg(not(target_os = "ios"))]
pub mod menu;
pub mod photos;
pub mod port;
pub mod reader;
pub mod runner;
pub mod signpost;
pub mod state;
#[cfg(not(target_os = "ios"))]
pub mod tray;

use std::sync::Arc;

use tauri::{Builder, Manager, WindowEvent};

pub use state::Engine;

/// The app on the type-erased runtime; the caller adds `.runtime(..)` and runs it with its own context.
pub fn builder(engine: Engine) -> Builder {
    let port = launch_port();
    let pool = Arc::new(image::Pool::new(
        std::thread::available_parallelism().map_or(4, |n| n.get().min(8)),
    ));
    let scheme = Arc::clone(&pool);
    let builder = Builder::default();
    // A phone has no menu bar: the page's own commands (palette, sheets) reach the same actions.
    #[cfg(not(target_os = "ios"))]
    let builder = builder
        .menu(|app| menu::build(app, actions::table()))
        .on_menu_event(|app, event| {
            commands::dispatch(app, event.id().as_ref());
        })
        // CEF leaves a new webview without keyboard focus, so the first keys (Cmd-K) went nowhere until a click.
        .on_page_load(|webview, payload| {
            if payload.event() == tauri::webview::PageLoadEvent::Finished
                && let Err(e) = webview.set_focus()
            {
                eprintln!("lab: focusing the webview: {e}");
            }
        });
    builder
        .manage(pool)
        .register_asynchronous_uri_scheme_protocol(image::SCHEME, move |ctx, request, responder| {
            let app = ctx.app_handle().clone();
            let path = request.uri().path().to_owned();
            scheme.run(image::parse_path(&path), move |wanted| {
                responder.respond(if wanted {
                    image::serve(&app.state::<state::Lab>(), &path)
                } else {
                    image::dropped()
                });
            });
        })
        .setup(move |app| {
            let lab = state::Lab::open(engine, port, &state::lab_home())?;
            #[cfg(not(target_os = "ios"))]
            let counts = lab.counts().unwrap_or(state::Counts {
                photos: 0,
                cards: 0,
            });
            app.manage(lab);
            #[cfg(not(target_os = "ios"))]
            tray::build(app.handle(), counts)?;
            Ok(())
        })
        .on_window_event(|window, event| {
            // Closing the window hides it: the tray's Open and a Dock click bring it back, Quit ends the app.
            if let WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let _ = window.hide();
            }
        })
        .invoke_handler(tauri::generate_handler![
            board::lab_board,
            commands::lab_image_base,
            commands::lab_port,
            commands::lab_counts,
            commands::lab_signpost,
            commands::lab_control_stall,
            commands::lab_control_input_delay,
            commands::lab_refresh_tray,
            commands::lab_thumb_window,
            commands::lab_run_action,
            commands::lab_window_theme,
            photos::photos_index,
            photos::photo_info,
            photos::photo_open_source,
            reader::reader_chapters,
            reader::reader_series,
        ])
}

fn launch_port() -> port::Port {
    port::Port::parse(std::env::args().skip(1)).unwrap_or_else(|e| {
        eprintln!("lab: {e}");
        std::process::exit(2);
    })
}

/// Runs `app` built by [`builder`]: the Dock click shows the window again.
pub fn run(app: Builder, context: tauri::Context) -> tauri::Result<()> {
    // Before the build, which starts the web engine: `--lab-reset` takes its storage and cache of this bundle id too.
    if launch_port().reset {
        let identifier = &context.config().identifier;
        if let Err(e) = state::wipe_web(std::env::var_os("HOME"), identifier) {
            eprintln!("lab: --lab-reset: {e}");
            std::process::exit(1);
        }
    }
    app.build(context)?.run(|handle, event| {
        #[cfg(target_os = "macos")]
        if let tauri::RunEvent::Reopen { .. } = event {
            tray::open(handle);
        }
        #[cfg(not(target_os = "macos"))]
        let _ = (handle, event);
    });
    Ok(())
}
