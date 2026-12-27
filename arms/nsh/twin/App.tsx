// The floor twin of the nsh arm (docs/PROTOCOL.md section 1): the same shell, empty pages, no core.
import { View } from "nsh";
import { start } from "../app/shell";
import { announceReady, type ScreenId } from "../app/store";

const empty = (id: ScreenId) => () => {
  announceReady(id);
  return <View testID={`page-${id}`} class="flex-1" />;
};

start({ photos: empty("photos"), board: empty("board"), reader: empty("reader"), theme: empty("theme"), due: empty("due") });
