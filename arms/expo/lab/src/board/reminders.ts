// One pending local notification at 09:00 for each card due today or later (src/board/due.ts says which). The system's
// pending list is brought in line after every change of the cards, and its count is read back and logged.
import * as Notifications from 'expo-notifications';

import { log } from '../port';
import { REMIND_HOUR, partsOf, reminderChanges, reminders } from './due';
import type { Board } from './model';

let ask = false;
let queue: Promise<unknown> = Promise.resolve();

/** The next pass asks for permission: called when a date is set. The system asks once, later calls answer at once. */
export const askOnNextPass = () => {
  ask = true;
};

async function pass(board: Board) {
  let permission = await Notifications.getPermissionsAsync();
  if (ask && !permission.granted) permission = await Notifications.requestPermissionsAsync();
  ask = false;
  if (permission.granted) {
    const { columns, cards } = board.get();
    const wanted = reminders(
      columns.flatMap((c) => cards[c.id] ?? []),
      new Date(),
    );
    const pending = await Notifications.getAllScheduledNotificationsAsync();
    const { cancel, add } = reminderChanges(
      pending.map((p) => ({ id: p.identifier, title: p.content.body ?? '' })),
      wanted,
    );
    for (const id of cancel) await Notifications.cancelScheduledNotificationAsync(id);
    for (const one of add)
      await Notifications.scheduleNotificationAsync({
        identifier: one.id,
        content: { title: 'Card due today', body: one.title, sound: true },
        trigger: {
          type: Notifications.SchedulableTriggerInputTypes.CALENDAR,
          ...partsOf(one.due),
          hour: REMIND_HOUR,
          minute: 0,
        },
      });
  }
  log(`lab.due-pending ${(await Notifications.getAllScheduledNotificationsAsync()).length}`);
}

/** Once, over the app's board: a pass now and after each change, one at a time. */
export function keepReminders(board: Board) {
  Notifications.setNotificationHandler({
    handleNotification: async () => ({
      shouldShowBanner: true,
      shouldShowList: true,
      shouldPlaySound: true,
      shouldSetBadge: false,
    }),
  });
  const run = () => {
    queue = queue.then(() => pass(board)).catch((error) => console.error(`lab: reminders: ${String(error)}`));
  };
  let cards = board.get().cards;
  board.subscribe(() => {
    if (board.get().cards === cards) return;
    cards = board.get().cards;
    run();
  });
  run();
}
