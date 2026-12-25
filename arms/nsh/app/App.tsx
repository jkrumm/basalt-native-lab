import { Board } from "./pages/board";
import { Photos } from "./pages/photos";
import { Reader } from "./pages/reader";
import { Theme } from "./pages/theme";
import { start } from "./shell";

start({ photos: Photos, board: Board, reader: Reader, theme: Theme });
