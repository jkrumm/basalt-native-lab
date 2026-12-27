// C2: every card action, declared once. The context menus, the Mac's menu bar, the palette and search sheet and the
// shortcuts read this table. It links no board: the page that has one is its `CardPort`.

export type Direction = "up" | "down" | "left" | "right";

/** What an action is asked about: a card, or for a column's action the column. */
export interface CardContext {
  card?: { id: number; columnId: number };
  column?: number;
  columns: { id: number; title: string }[];
  /** Whether `column` is shown sorted by estimate. */
  sorted: boolean;
}

export interface CardPort {
  context: (card?: number, column?: number) => CardContext;
  rename: (card: number) => void;
  estimate: (card: number) => void;
  due: (card: number) => void;
  duplicate: (card: number) => void;
  remove: (card: number) => void;
  moveTo: (card: number, column: number) => void;
  nudge: (card: number, direction: Direction) => void;
  sort: (column: number) => void;
}

export interface CardAction {
  id: string;
  title: string;
  shortcut?: string;
  destructive?: boolean;
  allowed: (context: CardContext) => boolean;
  checked?: (context: CardContext) => boolean;
  /** An action over one of several targets has one entry per choice. */
  choices?: (context: CardContext) => { value: number; title: string }[];
  run: (port: CardPort, context: CardContext, choice?: number) => void;
}

const onCard = ({ card }: CardContext) => card !== undefined;

const others = ({ card, columns }: CardContext) =>
  columns.filter(({ id }) => id !== card?.columnId).map(({ id, title }) => ({ value: id, title }));

/** Whether a column lies beside the card's on that side. */
function beside({ card, columns }: CardContext, by: -1 | 1): boolean {
  const index = columns.findIndex(({ id }) => id === card?.columnId);
  return index >= 0 && columns[index + by] !== undefined;
}

function move(direction: Direction): CardAction {
  return {
    id: `move.${direction}`,
    title: `Move ${direction[0].toUpperCase()}${direction.slice(1)}`,
    shortcut: `mod+alt+${direction}`,
    // A step up or down is in the core's order, which a column sorted by estimate does not show.
    allowed: (context) => {
      if (!context.card) return false;
      if (direction === "left") return beside(context, -1);
      if (direction === "right") return beside(context, 1);
      return !context.sorted;
    },
    run: (port, { card }) => card && port.nudge(card.id, direction),
  };
}

export const CARD_ACTIONS: readonly CardAction[] = [
  {
    id: "move",
    title: "Move to",
    allowed: (context) => onCard(context) && others(context).length > 0,
    choices: others,
    run: (port, { card }, column) => card && column !== undefined && port.moveTo(card.id, column),
  },
  move("up"),
  move("down"),
  move("left"),
  move("right"),
  { id: "rename", title: "Rename", shortcut: "mod+return", allowed: onCard, run: (port, { card }) => card && port.rename(card.id) },
  {
    id: "duplicate",
    title: "Duplicate",
    shortcut: "mod+d",
    allowed: onCard,
    run: (port, { card }) => card && port.duplicate(card.id),
  },
  {
    id: "estimate",
    title: "Set Estimate",
    shortcut: "mod+e",
    allowed: onCard,
    run: (port, { card }) => card && port.estimate(card.id),
  },
  { id: "due", title: "Set Due Date", shortcut: "mod+shift+e", allowed: onCard, run: (port, { card }) => card && port.due(card.id) },
  {
    id: "sort",
    title: "Sort by estimate",
    shortcut: "mod+alt+s",
    allowed: ({ column }) => column !== undefined,
    checked: ({ sorted }) => sorted,
    run: (port, { column }) => column !== undefined && port.sort(column),
  },
  {
    id: "delete",
    title: "Delete",
    shortcut: "mod+backspace",
    destructive: true,
    allowed: onCard,
    run: (port, { card }) => card && port.remove(card.id),
  },
];

/** An allowed action, bound to what it was asked about. */
export interface Offer {
  id: string;
  title: string;
  shortcut?: string;
  destructive?: boolean;
  checked?: boolean;
  choices?: { id: string; title: string; run: () => void }[];
  run: () => void;
}

/** The offers as items of a system menu: the Mac's menu bar and its context menu. */
export function menuOf(offered: readonly Offer[]) {
  return offered.map(({ title, shortcut, checked, choices, run }) =>
    choices
      ? { label: title, submenu: choices.map((choice) => ({ label: choice.title, onSelect: choice.run })) }
      : { label: title, shortcut, checked, onSelect: run },
  );
}

export function offers(port: CardPort, card?: number, column?: number): Offer[] {
  const context = port.context(card, column);
  return CARD_ACTIONS.filter((action) => action.allowed(context)).map((action) => ({
    id: action.id,
    title: action.title,
    shortcut: action.shortcut,
    destructive: action.destructive,
    checked: action.checked?.(context),
    choices: action.choices?.(context).map(({ value, title }) => ({
      id: `${action.id}:${value}`,
      title,
      run: () => action.run(port, context, value),
    })),
    run: () => action.run(port, context),
  }));
}
