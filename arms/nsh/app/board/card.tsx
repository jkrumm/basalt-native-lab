import { computed, platform, type PressEvent, signal, Text, View } from "nsh";
import { Button, ContextMenu, Input } from "nsh/base";
import { Menu } from "nsh/desktop";
import { offered } from "../actions";
import { menuOf } from "../card-actions";
import { badge, dayOf } from "../due";
import { RECOLOUR } from "../motion";
import { react } from "../store";
import { type Card, commit, draft, drop, edit, editing, field, find, openDue, select, selected, sorted } from "./model";

/** The card a drag is over, and on which half of it. */
const over = signal<{ id: number; after: boolean } | null>(null);

/** B5 on the Mac: the system's menu at the pointer. */
function popup(card: Card, at: { x: number; y: number }): void {
  select(card.id);
  Menu.popup(menuOf(offered(card.id)), at);
}

/** B5 on the iPhone: the items of the system's context menu. */
function menuItems(card: Card) {
  return offered(card.id).map(({ id, title, checked, destructive, choices }) => ({
    id,
    label: title,
    checked,
    destructive,
    items: choices?.map((choice) => ({ id: choice.id, label: choice.title })),
  }));
}

function choose(card: Card, chosen: string): void {
  for (const offer of offered(card.id)) {
    if (offer.id === chosen) return offer.run();
    const choice = offer.choices?.find(({ id }) => id === chosen);
    if (choice) return choice.run();
  }
}

/** A cell of a column: recycled for other cards, so everything it shows is read from `card()`. */
export function CardView(props: { card: () => Card }) {
  const card = () => props.card();
  const isEditing = computed(() => editing() === card().id);
  const isTitleEditing = computed(() => isEditing() && field() === "title");
  const isScoring = computed(() => isEditing() && field() === "estimate");
  const estimate = () => card().estimate ?? undefined;
  const due = () => card().due ?? undefined;
  const overdue = () => (due() ?? "9999") < dayOf(new Date());
  const isSelected = computed(() => selected() === card().id);
  // A column sorted by estimate places a card by its estimate, so it draws no drop line.
  const line = computed(() =>
    over()?.id === card().id && !sorted(card().columnId) ? (over()?.after ? "after" : "before") : null,
  );

  const press = (event: PressEvent) => {
    if (isEditing()) return;
    // A double click edits; on the iPhone a tap on the selected card does.
    if (event.clickCount === 2 || (!platform.desktop && isSelected())) edit(card().id);
    else select(card().id);
  };

  const face = () => (
    <View
      testID={`card-${card().id}`}
      // While edited the card is no element of its own, else it hides its field from VoiceOver and the drivers.
      accessible={!isEditing()}
      accessibilityLabel={card().title}
      accessibilityValue={{
        text: `${estimate() === undefined ? "No estimate" : `Estimate ${estimate()}`}${due() ? `, due ${badge(due() as string)}` : ""}`,
      }}
      accessibilityState={{ selected: isSelected() }}
      dragValue={isEditing() ? undefined : card().id}
      dragPreview={
        <Text class="w-48 rounded-lg border border-ring bg-card px-3 py-2 text-sm text-foreground">{card().title}</Text>
      }
      canDrop={(id) => id !== card().id}
      onDragOver={({ y, height }) => over.set({ id: card().id, after: y > height / 2 })}
      onDragLeave={() => over.set(null)}
      onDrop={({ value, y, height }) => {
        over.set(null);
        drop(value as number, card().columnId, card().id, y > height / 2);
      }}
      onPress={press}
      // The card is one element and hides the badge inside it, so assistive technologies reach the estimate here.
      accessibilityActions={[
        { name: "estimate", label: "Edit estimate" },
        { name: "due", label: "Set due date" },
      ]}
      onAccessibilityAction={({ actionName }) => (actionName === "due" ? openDue(card().id) : edit(card().id, "estimate"))}
      style={RECOLOUR}
      onContextMenu={platform.desktop ? ({ pagePosition }) => popup(card(), pagePosition) : undefined}
      class="mx-2 mb-2 gap-1 rounded-lg border border-border bg-card px-3 py-2 data-dragging:opacity-40"
      classList={{ "border-ring": isSelected(), "border-t-2 border-t-ring": line() === "before", "border-b-2 border-b-ring": line() === "after" }}
    >
      <If when={isTitleEditing()}>
        <Input
          testID="card-title"
          accessibilityLabel="Card title"
          value={draft()}
          onChange={({ value }) => react(() => draft.set(value))}
          onSubmit={() => commit("title")}
          onBlur={() => commit("title")}
          autoFocus
          selectTextOnFocus
          returnKeyType="done"
          class="h-5 p-0 text-sm text-foreground"
        />
      </If>
      <If when={!isTitleEditing()}>
        <Text class="h-5 line-clamp-1 text-sm text-foreground">
          {card().title}
        </Text>
      </If>
      <View class="flex-row items-center justify-between">
        <Text class="flex-1 text-xs text-muted-foreground">{card().label}</Text>
        <If when={due() !== undefined}>
          <Button
            testID={`due-${card().id}`}
            accessibilityLabel={`Due ${badge(due() ?? "2000-01-01")}`}
            onPress={() => openDue(card().id)}
            class="mr-2 h-4 items-center justify-center rounded-full bg-muted px-1.5 active:opacity-70"
          >
            <Text class="text-xs" classList={{ "text-destructive": overdue(), "text-foreground": !overdue() }}>
              {due() === undefined ? "" : badge(due() as string)}
            </Text>
          </Button>
        </If>
        <If when={isScoring()}>
          <Input
            testID="card-estimate"
            accessibilityLabel="Estimate"
            value={draft()}
            onChange={({ value }) => react(() => draft.set(value))}
            onSubmit={() => commit("estimate")}
            onBlur={() => commit("estimate")}
            autoFocus
            selectTextOnFocus
            // The number pad has no return key.
            keyboardType="numbers-and-punctuation"
            maxLength={2}
            returnKeyType="done"
            class="h-4 w-8 rounded-full bg-muted px-1.5 py-0 text-right text-xs text-foreground"
          />
        </If>
        <If when={!isScoring()}>
          <Button
            testID={`estimate-${card().id}`}
            accessibilityLabel={estimate() === undefined ? "No estimate" : `Estimate ${estimate()}`}
            onPress={() => edit(card().id, "estimate")}
            class="h-4 min-w-6 items-center justify-center rounded-full bg-muted px-1.5 active:opacity-70"
          >
            <Text class="text-xs text-foreground">{estimate() ?? "–"}</Text>
          </Button>
        </If>
      </View>
    </View>
  );

  return platform.desktop ? (
    face()
  ) : (
    <ContextMenu
      items={menuItems(card())}
      onSelect={({ id }) => {
        const found = find(card().id);
        if (found) choose(found, id);
      }}
      trigger={face()}
    />
  );
}
