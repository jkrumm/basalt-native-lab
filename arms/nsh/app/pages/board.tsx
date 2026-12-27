// The Board, B1 to B7; its parts are in ../board.
import { cleanup, effect, keymap, List, type ListRef, platform, Scroll, type ScrollRef, signal, Text, View, windowSize } from "nsh";
import { Button, MenuButton } from "nsh/base";
import { boardPort, inText, offered, paletteOpen } from "../actions";
import { offers } from "../card-actions";
import { DueEditor } from "../board/due-editor";
import { CardView } from "../board/card";
import { close as closePalette, Palette } from "../board/palette";
import * as board from "../board/model";
import { announceReady, react, screen } from "../store";

/** The iPhone shows two columns a page, as the other iPhone arms do. */
const PER_PAGE = 2;

function ColumnView(props: { column: board.Column; reveal: () => void }) {
  const { id, title } = props.column;
  let list: ListRef | undefined;
  // A card can be asked for before this column is on screen, as from the Due screen: a list scrolls once it has a size.
  const laidOut = signal(false);
  const sort = () => {
    const port = boardPort();
    return port ? offers(port, undefined, id).filter((offer) => offer.id === "sort") : [];
  };
  effect(() => {
    if (!laidOut()) return;
    const index = board.shown(id).findIndex((card) => card.id === board.reveal());
    if (index < 0) return;
    props.reveal();
    list?.scrollToIndex({ index, viewPosition: 0.3 });
    // After this run: the effect reads the signal it clears.
    queueMicrotask(() => board.reveal.set(undefined));
  });
  return (
    <View
      testID={`column-${id}`}
      role="group"
      accessibilityLabel={`${title} column`}
      onLayout={() => laidOut.set(true)}
      onDrop={({ value }) => board.drop(value as number, id)}
      class="flex-1 border-r border-border data-drag-over:bg-muted"
    >
      <View class="h-10 flex-row items-center justify-between px-4">
        <Text role="header" class="text-sm font-semibold text-foreground">
          {title}
        </Text>
        <View class="flex-row items-center gap-2">
          <Text class="text-xs text-muted-foreground">{board.shown(id).length}</Text>
          <MenuButton
            testID={`column-menu-${id}`}
            accessibilityLabel={`${title} column menu`}
            items={sort().map((offer) => ({ id: offer.id, label: offer.title, checked: offer.checked }))}
            onSelect={() => sort()[0]?.run()}
            class="size-7 items-center justify-center rounded-md active:opacity-70"
          >
            <Text class="text-sm text-muted-foreground">⋯</Text>
          </MenuButton>
        </View>
      </View>
      <List
        ref={(ref: ListRef) => (list = ref)}
        each={board.shown(id)}
        keyExtractor={(card) => String(card.id)}
        estimatedItemSize={62}
        contentStyle={{ paddingBottom: platform.desktop ? 0 : 100 }}
        class="flex-1"
      >
        {(card) => <CardView card={card} />}
      </List>
    </View>
  );
}

function Tool(props: { label: string; symbol: string; onPress: () => void }) {
  return (
    <Button accessibilityLabel={props.label} onPress={props.onPress} class="size-9 items-center justify-center rounded-lg active:opacity-70">
      <Text class="text-lg text-foreground">{props.symbol}</Text>
    </Button>
  );
}

/** B1 on the iPhone: a chip per column over pages of two. */
function Pages() {
  let pager: ScrollRef | undefined;
  const turn = (index: number) => pager?.scrollTo({ x: Math.floor(index / PER_PAGE) * windowSize().width, animated: true });
  const pages = () => Array.from({ length: Math.ceil(board.columns().length / PER_PAGE) }, (_, page) => page);
  return (
    <View class="flex-1">
      <View class="flex-row items-center gap-1 px-2 py-1">
        <Each of={board.columns()}>
          {(column, index) => (
            <Button
              accessibilityLabel={`Show ${column().title}`}
              onPress={() => react(() => turn(index()))}
              class="rounded-full bg-muted px-3 py-1.5 active:opacity-70"
            >
              <Text class="text-xs text-foreground">{column().title}</Text>
            </Button>
          )}
        </Each>
        <View class="flex-1" />
        <Tool label="Undo" symbol="↶" onPress={() => board.undo()} />
        <Tool label="Redo" symbol="↷" onPress={() => board.redo()} />
        <Tool label="Search Cards" symbol="⌕" onPress={() => react(() => paletteOpen.set(true))} />
      </View>
      <Scroll ref={(ref: ScrollRef) => (pager = ref)} horizontal pagingEnabled scrollbar={false} class="flex-1">
        <Each of={pages()}>
          {(page) => (
            <View class="flex-row" style={{ width: windowSize().width }}>
              <Each of={board.columns().slice(page() * PER_PAGE, (page() + 1) * PER_PAGE)}>
                {(column) => (
                  <ColumnView
                    column={column()}
                    reveal={() => turn(board.columns().findIndex(({ id }) => id === column().id))}
                  />
                )}
              </Each>
            </View>
          )}
        </Each>
      </Scroll>
    </View>
  );
}

export function Board() {
  announceReady("board", board.loaded);
  board.load();
  boardPort.set({
    undo: board.undo,
    redo: board.redo,
    selected: board.selected,
    context: (card, column) => {
      const found = board.find(card);
      const of = column ?? found?.columnId;
      return { card: found, column: of, columns: board.columns(), sorted: of !== undefined && board.sorted(of) };
    },
    rename: (card) => board.edit(card),
    estimate: (card) => board.edit(card, "estimate"),
    due: board.openDue,
    duplicate: (card) => void board.duplicate(card),
    remove: (card) => void board.remove(card),
    moveTo: (card, column) => void board.moveTo(card, column),
    nudge: (card, direction) => void board.nudge(direction, card),
    sort: board.toggleSort,
  });
  // Leaving the screen ends what was open on it. The Mac unmounts the page; the iPhone keeps it, hidden.
  const leave = () => {
    if (paletteOpen()) react(closePalette);
    if (board.dueEditing() !== undefined) react(board.closeDue);
    void board.commit();
  };
  effect(() => {
    // After this run: ending both writes signals.
    if (screen() !== "board") queueMicrotask(leave);
  });
  cleanup(() => {
    boardPort.set(undefined);
    leave();
  });
  if (platform.desktop) {
    const open = () => {
      if (!inText()) offered().find((offer) => offer.id === "rename")?.run();
    };
    cleanup(keymap.bind("return", open, { scope: "app" }));
  }

  return (
    <View testID="page-board" role="group" accessibilityLabel="Board" class="flex-1 bg-background">
      <If when={board.failure() !== null}>
        <Text class="px-4 py-2 text-sm text-destructive">{board.failure()}</Text>
      </If>
      <If when={platform.desktop}>
        <View class="flex-1 flex-row">
          <Each of={board.columns()}>{(column) => <ColumnView column={column()} reveal={() => {}} />}</Each>
        </View>
      </If>
      <If when={!platform.desktop}>
        <Pages />
      </If>
      <Palette />
      <DueEditor />
    </View>
  );
}
