import { currentWindow } from "nsh/desktop";
import { Notifications, platform } from "nsh";
import { remindAtLaunch } from "./board/model";
import { Board } from "./pages/board";
import { Due } from "./pages/due";
import { Photos } from "./pages/photos";
import { Reader } from "./pages/reader";
import { Theme } from "./pages/theme";
import { start } from "./shell";
import { goto, launch } from "./store";

start({ photos: Photos, board: Board, reader: Reader, theme: Theme, due: Due });

if (!launch.failure) {
  // A press that started the app waits for this listener (C2).
  Notifications.on("press", () => {
    goto("due");
    if (platform.desktop) currentWindow().focus();
  });
  // The pending notifications are made right at launch, whichever screen opens.
  void remindAtLaunch();
}
