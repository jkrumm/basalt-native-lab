// The declared actions as the system's action sheets.
import { router } from 'expo-router';
import { ActionSheetIOS } from 'react-native';

import { react } from '../port';
import { offered, type ActionId, type Choice, type Context, type Host } from './actions';

export function showSheet(title: string | undefined, choices: (Choice & { destructive?: boolean })[]) {
  const destructive = choices.findIndex((c) => c.destructive);
  ActionSheetIOS.showActionSheetWithOptions(
    {
      title,
      options: [...choices.map((c) => c.label), 'Cancel'],
      destructiveButtonIndex: destructive < 0 ? undefined : destructive,
      cancelButtonIndex: choices.length,
    },
    (index) => {
      const choice = choices[index];
      if (choice) react(choice.run);
    },
  );
}

export const hostOf = ({ board }: Context): Host => ({
  rename: (id) => board.edit(id),
  pickDue: (id) => router.push(`/date/${id}`),
  choose: showSheet,
});

/** A long press: the card's or the column's menu. */
export function showActions(context: Context) {
  const items = offered(context, hostOf(context));
  if (items.length) react(() => showSheet(context.card?.title, items));
}

/** A badge: one action at once. */
export function runAction(id: ActionId, context: Context) {
  const [item] = offered(context, hostOf(context), id);
  if (item) react(item.run);
}
