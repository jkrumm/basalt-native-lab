// SPEC R1 to R6: the chart, then the chapters as the rows of one list; find and contents drive it.
import { cleanup, computed, effect, linkedSignal, List, type ListRef, platform, signal, Text, View } from "nsh";
import { Button, TextView } from "nsh/base";
import { Reader as Corpus, type SeriesPoint } from "lab-nsh";
import { findStep } from "../actions";
import { announceReady, detail, launch, query, react } from "../store";
import { SeriesChart } from "./reader-chart";
import { FindBar } from "./reader-find";
import { cutFences, findMatches, type Heading, headings, type Match, shareAbove } from "./reader-text";

interface Chapter {
  index: number;
  markdown: string;
}

/** The chapter a jump or a find step goes to, and the range of its plain text to bring into view. */
interface Target {
  chapter: number;
  range?: { start: number; end: number };
  /** Set by the row that scrolled to it, so a row bound to the chapter later does not scroll there again. */
  done?: boolean;
}

const plainText = (markdown: string) => TextView.plainText(TextView.parse(markdown));

async function loadChapters(): Promise<Chapter[]> {
  const infos = await Corpus.readerChapters();
  return Promise.all(
    infos.map(async (_, index) => ({ index, markdown: cutFences((await Corpus.readerChapter(index)).text) })),
  );
}

export function Reader() {
  const chapters = signal<Chapter[]>([]);
  const days = signal<SeriesPoint[]>([]);
  const failure = signal("");
  const drawn = signal(false);
  // A new query starts at its first match.
  const current = linkedSignal(() => (query(), 0));
  const target = signal<Target | null>(null);
  let list: ListRef | undefined;
  let viewport = 0;

  announceReady("reader", () => drawn() && days().length > 0);
  if (!launch.failure) {
    const fail = (error: Error) => failure.set(error.message);
    loadChapters().then((loaded) => chapters.set(loaded), fail);
    Corpus.readerSeries().then((points) => days.set(points), fail);
  }

  // Read only once there is a query: the plain text of the whole corpus is parsed for it.
  let parsed: { of: Chapter[]; texts: string[] } | undefined;
  const texts = () => {
    if (parsed?.of !== chapters()) parsed = { of: chapters(), texts: chapters().map((c) => plainText(c.markdown)) };
    return parsed.texts;
  };
  const matches = computed<Match[]>(() => (query() ? findMatches(texts(), query()) : []));
  const match = () => matches()[current()];

  const show = (next: Target) => {
    list?.scrollToIndex({ index: next.chapter, animated: false });
    // The row that shows the chapter takes the range from here, now or once the list has bound it.
    target.set(next);
  };
  const showMatch = (found: Match) => show({ chapter: found.chapter, range: { start: found.start, end: found.end } });

  // The query's first match comes into view as it is typed. After the effect, as showing it writes the target.
  effect(() => {
    // A query typed on another screen waits for the first row: nothing can scroll before it.
    const first = matches()[0];
    if (first && drawn()) queueMicrotask(() => react(() => showMatch(first)));
  });

  const step = (by: 1 | -1) => {
    if (!matches().length) return;
    react(() => {
      current.set((current() + by + matches().length) % matches().length);
      showMatch(match()!);
    });
  };
  queueMicrotask(() => findStep.set(step));
  cleanup(() => findStep.set(undefined));

  const jump = ({ chapter, title }: Heading) => {
    react(() => {
      detail.set(null);
      const at = plainText(chapters()[chapter].markdown).indexOf(title);
      // A chapter's first heading is its top; a later one is found in its text.
      show({ chapter, range: at > 0 ? { start: at, end: at + title.length } : undefined });
    });
  };
  const contents = computed(() => headings(chapters().map((c) => c.markdown)));
  const openContents = () =>
    react(() =>
      detail.set({
        title: "Contents",
        body: () => (
          <View testID="reader-contents">
            {contents().map((heading, index) => (
              <Entry heading={heading} index={index} jump={jump} />
            ))}
          </View>
        ),
      }),
    );

  return (
    <View testID="page-reader" class="flex-1 flex-row">
      <If when={platform.desktop}>
        <View class="w-56 border-r border-border">
          <Text role="header" class="px-3 pt-3 pb-1 text-xs font-semibold text-muted-foreground">
            Contents
          </Text>
          <List testID="reader-contents" each={contents()} estimatedItemSize={28} class="flex-1">
            {(heading, index) => <Entry heading={heading()} index={index()} jump={jump} />}
          </List>
        </View>
      </If>
      <View class="flex-1">
        <If when={!platform.desktop}>
          <Button
            testID="reader-open-contents"
            accessibilityLabel="Table of Contents"
            onPress={openContents}
            class="items-start px-4 py-2 active:opacity-70"
          >
            <Text class="text-sm text-foreground">Contents</Text>
          </Button>
        </If>
        <If when={query() !== ""}>
          <FindBar count={matches().length} current={current()} step={step} />
        </If>
        <If when={failure() !== ""}>
          <Text class="p-4 text-muted-foreground">{failure()}</Text>
        </If>
        {/* R4: one selectable view around the list, so a selection runs from a chapter into the next while both rows exist. */}
        <View selectable class="flex-1" onLayout={(event) => (viewport = event.bounds.size.height)}>
          <List
            testID="reader-body"
            ref={(ref: ListRef) => (list = ref)}
            each={chapters()}
            estimatedItemSize={6000}
            // The iPhone's tab bar floats over the page's end.
            contentStyle={{ paddingBottom: platform.desktop ? 0 : 90 }}
            header={<SeriesChart days={days()} />}
            class="flex-1"
          >
            {(chapter) => {
              const size = signal({ width: 0, height: 0 });
              const mine = () => (match()?.chapter === chapter().index ? match() : undefined);
              const found = computed(() => matches().filter((m) => m.chapter === chapter().index));
              // nsh's reveal (TextView.revealRange) leaves a List alone, so the row places the range with the List's offset.
              effect(() => {
                const next = target();
                if (!next?.range || next.done || next.chapter !== chapter().index || !size().height) return;
                const { start } = next.range;
                // A frame later: a recycled row has its own size by then, and the jump to the chapter is applied.
                requestAnimationFrame(() => {
                  if (next.done) return;
                  next.done = true;
                  const down = shareAbove(texts()[next.chapter], start, size().width) * size().height;
                  // Negative: a positive viewOffset pushes the row down, as in React Native.
                  const viewOffset = -Math.max(0, down - viewport / 2);
                  list?.scrollToIndex({ index: next.chapter, animated: false, viewOffset });
                });
              });
              return (
                <View
                  testID="reader-chapter"
                  class="px-4 py-2"
                  onLayout={(event) => {
                    size.set(event.bounds.size);
                    drawn.set(true);
                  }}
                >
                  <TextView
                    selectable
                    markdown={chapter().markdown}
                    searchMatches={found()}
                    currentSearchMatch={mine() ? found().indexOf(mine()!) : null}
                    class="text-foreground"
                  />
                </View>
              );
            }}
          </List>
        </View>
      </View>
    </View>
  );
}

function Entry(props: { heading: Heading; index: number; jump: (to: Heading) => void }) {
  return (
    <Button
      testID={`reader-heading-${props.index}`}
      accessibilityLabel={props.heading.title}
      onPress={() => props.jump(props.heading)}
      class={`items-start py-1.5 pr-2 hover:bg-muted active:opacity-70 ${props.heading.level === 1 ? "pl-3" : "pl-6"}`}
    >
      <Text class={`text-sm ${props.heading.level === 1 ? "text-foreground" : "text-muted-foreground"}`}>
        {props.heading.title}
      </Text>
    </Button>
  );
}
