// Every card action, declared once: its id, its title and when it is allowed. The card's menu, the column's menu, the
// search sheet and the badges read this and keep no list of their own. The arm has no keyboard shortcut for a card
// action. Pure: tested without the app.
import type { Card } from '../core';
import type { Board } from './model';

export const ESTIMATES = Array.from({ length: 14 }, (_, value) => value);

export interface Context {
  board: Board;
  card?: Card;
  /** A column's menu names it; a card's is the card's own. */
  column?: number;
}

/** What a surface does its own way. */
export interface Host {
  rename: (id: number) => void;
  pickDue: (id: number) => void;
  /** A second list, for an action with a value. */
  choose: (title: string, choices: Choice[]) => void;
}

export interface Choice {
  label: string;
  run: () => void;
}

export interface Item extends Choice {
  id: ActionId;
  destructive?: boolean;
  /** The action goes on in a place of its own (a date sheet), so a surface does not close itself. */
  stays?: boolean;
}

export type ActionId = 'move' | 'rename' | 'duplicate' | 'delete' | 'estimate' | 'due' | 'sort';

interface Action {
  id: ActionId;
  title: (context: Context) => string;
  allowed: (context: Context) => boolean;
  /** The action as the rows a surface shows; `done` is called once it has run. */
  items: (context: Context, host: Host, title: string, done: () => void) => Omit<Item, 'id'>[];
}

const columnOf = ({ card, column }: Context) => card?.columnId ?? column;

/** A card is there and its title is not being edited. */
const onCard = ({ board, card }: Context) => !!card && board.get().editing !== card.id;

const once = (label: string, run: () => void, done: () => void) => [{ label, run: () => (run(), done()) }];

export const ACTIONS: readonly Action[] = [
  {
    id: 'move',
    title: () => 'Move',
    allowed: onCard,
    items: ({ board, card }, _host, title, done) =>
      board
        .get()
        .columns.filter((column) => column.id !== card!.columnId)
        .flatMap((column) =>
          once(`${title} to ${column.title}`, () => board.move(card!.id, column.id, Number.MAX_SAFE_INTEGER), done),
        ),
  },
  {
    id: 'rename',
    title: () => 'Rename',
    allowed: onCard,
    items: ({ card }, host, title, done) => once(title, () => host.rename(card!.id), done),
  },
  {
    id: 'estimate',
    title: () => 'Set estimate',
    allowed: onCard,
    items: ({ board, card }, host, title, done) => [
      {
        label: title,
        stays: true,
        run: () =>
          host.choose(
            `${title}: ${card!.title}`,
            [...ESTIMATES, undefined].map((value) => ({
              label: value === undefined ? 'No estimate' : String(value),
              run: () => (board.estimate(card!.id, value), done()),
            })),
          ),
      },
    ],
  },
  {
    id: 'due',
    title: () => 'Set due date',
    allowed: onCard,
    items: ({ card }, host, title) => [{ label: title, stays: true, run: () => host.pickDue(card!.id) }],
  },
  {
    id: 'sort',
    title: (context) =>
      context.board.get().byEstimate.includes(columnOf(context)!) ? 'Stop sorting by estimate' : 'Sort by estimate',
    allowed: (context) => {
      const column = columnOf(context);
      const editing = context.board.get().editing;
      return column !== undefined && (editing === undefined || context.board.card(editing)?.columnId !== column);
    },
    items: (context, _host, title, done) => {
      const column = columnOf(context)!;
      const sorted = context.board.get().byEstimate.includes(column);
      return once(title, () => context.board.sortByEstimate(column, !sorted), done);
    },
  },
  {
    id: 'duplicate',
    title: () => 'Duplicate',
    allowed: onCard,
    items: ({ board, card }, _host, title, done) => once(title, () => board.duplicate(card!.id), done),
  },
  {
    id: 'delete',
    title: () => 'Delete',
    allowed: onCard,
    items: ({ board, card }, _host, title, done) =>
      once(title, () => board.remove(card!.id), done).map((item) => ({ ...item, destructive: true })),
  },
];

/** The rows of every allowed action, or of one (a badge). */
export function offered(context: Context, host: Host, only?: ActionId, done: () => void = () => {}): Item[] {
  return ACTIONS.filter((action) => (!only || action.id === only) && action.allowed(context)).flatMap((action) =>
    action.items(context, host, action.title(context), done).map((item) => ({ ...item, id: action.id })),
  );
}
