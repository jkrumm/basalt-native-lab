//! The shell of the Tauri arm (plan row nl-tauri-shell): menu bar from `actions.json`, tray, port, the `lab` image scheme
//! and the commands the page calls, over `lab-core`. Runtime-free: `arms/tauri/cef` and `arms/tauri/wry` each add theirs.

pub mod actions;
pub mod board;
pub mod commands;
pub mod image;
pub mod menu;
pub mod photos;
pub mod port;
pub mod reader;
pub mod runner;
pub mod signpost;
pub mod state;
pub mod tray;

use tauri::{Builder, Manager, RunEvent, WindowEvent, webview::PageLoadEvent};

pub use state::Engine;

/// The app on the type-erased runtime; the caller adds `.runtime(..)` and runs it with its own context.
pub fn builder(engine: Engine) -> Builder {
    let port = port::Port::parse(std::env::args().skip(1)).unwrap_or_else(|e| {
        eprintln!("lab: {e}");
        std::process::exit(2);
    });
    let pool = image::Pool::new(std::thread::available_parallelism().map_or(4, |n| n.get().min(8)));
    Builder::default()
        .register_asynchronous_uri_scheme_protocol(image::SCHEME, move |ctx, request, responder| {
            let app = ctx.app_handle().clone();
            let path = request.uri().path().to_owned();
            pool.run(move || responder.respond(image::serve(&app.state::<state::Lab>(), &path)));
        })
        .menu(|app| menu::build(app, actions::table()))
        .on_menu_event(|app, event| {
            commands::dispatch(app, event.id().as_ref());
        })
        .setup(move |app| {
            let lab = state::Lab::open(engine, port, &state::lab_home())?;
            let counts = lab.counts().unwrap_or(state::Counts {
                photos: 0,
                cards: 0,
            });
            app.manage(lab);
            tray::build(app.handle(), counts)?;
            Ok(())
        })
        // CEF leaves a new webview without keyboard focus, so the first keys (Cmd-K) went nowhere until a click.
        .on_page_load(|webview, payload| {
            if payload.event() == PageLoadEvent::Finished
                && let Err(e) = webview.set_focus()
            {
                eprintln!("lab: focusing the webview: {e}");
            }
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
            commands::lab_run_action,
            photos::photos_index,
            photos::photo_info,
            photos::photo_open_source,
            reader::reader_chapters,
            reader::reader_series,
        ])
}

/// Runs `app` built by [`builder`]: the Dock click shows the window again.
pub fn run(app: Builder, context: tauri::Context) -> tauri::Result<()> {
    app.build(context)?.run(|handle, event| {
        if let RunEvent::Reopen { .. } = event {
            tray::open(handle);
        }
    });
    Ok(())
}
