// B2, drawn by the arm (spec/PARITY.md): one pan over the whole board, armed by a long press. It sits above the
// columns and works from positions, so a recycled cell takes no part in a drag. A card lifted and let go where it was
// opens its menu (B5).
import { useRef, useState, type ComponentRef } from 'react';
import { View, type LayoutChangeEvent, type ScrollView } from 'react-native';
import type { FlashListRef } from '@shopify/flash-list';
import { usePanGesture, useSimultaneousGestures, useTapGesture } from 'react-native-gesture-handler';
import Animated, { useAnimatedStyle, useSharedValue } from 'react-native-reanimated';

import type { Card } from '../core';
import { react } from '../port';
import { CardFace } from './card';
import { HEADER, PER_PAGE, ROW, columnAt, dropPosition, lineRow, rowAt, type Point, type Scroll } from './geometry';
import { showActions } from './menu';
import type { Board } from './model';

const EDGE_X = 28;
const EDGE_Y = 56;
const STEP_Y = 10;
const PAGE_EVERY_MS = 700;
/** A finger that travels less than this has not dragged. */
const SLOP = 8;

interface Dragged {
  card: Card;
  /** The finger inside the card. */
  grab: Point;
  from: Point;
  point: Point;
  moved: boolean;
  paged: number;
  timer: ReturnType<typeof setInterval>;
}

export function useDrag(board: Board, shown: Record<number, Card[]>, bottom: number) {
  const pager = useRef<ComponentRef<typeof ScrollView>>(null);
  const lists = useRef<(FlashListRef<Card> | null)[]>([]);
  const scroll = useRef<Scroll & { y: number[] }>({ x: 0, y: [] }).current;
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [card, setCard] = useState<Card>();
  const drag = useRef<Dragged>(undefined);
  const width = size.width / PER_PAGE;

  const ghost = useSharedValue<Point>({ x: 0, y: 0 });
  const line = useSharedValue<Point>({ x: 0, y: 0 });
  const lineOn = useSharedValue(1);
  const ghostStyle = useAnimatedStyle(() => ({ transform: [{ translateX: ghost.value.x }, { translateY: ghost.value.y }] }));
  const lineStyle = useAnimatedStyle(() => ({
    opacity: lineOn.value,
    transform: [{ translateX: line.value.x }, { translateY: line.value.y }],
  }));

  /** The column and row under the finger. */
  const target = (point: Point) => {
    const columns = board.get().columns;
    const index = columnAt(point, scroll, width, columns.length);
    return { index, column: columns[index]!, row: rowAt(point, scroll, index) };
  };

  const cardAt = (point: Point) => {
    const at = target(point);
    return { ...at, card: at.row < 0 ? undefined : shown[at.column.id]?.[at.row] };
  };

  const follow = () => {
    const now = drag.current;
    if (!now) return;
    const { point, grab } = now;
    const { index, column, row } = target(point);
    const at = lineRow(board.get().cards[column.id] ?? [], shown[column.id] ?? [], now.card.id, row);
    // A column sorted by estimate places the card by its estimate, so no drop line is drawn there.
    lineOn.value = board.get().byEstimate.includes(column.id) ? 0 : 1;
    ghost.value = { x: point.x - grab.x, y: point.y - grab.y };
    line.value = { x: index * width - scroll.x, y: Math.max(HEADER, HEADER + at * ROW - (scroll.y[index] ?? 0) - 5) };
  };

  /** Scrolls the pager or the column while the finger rests at an edge. */
  const tick = () => {
    const now = drag.current;
    if (!now?.moved) return;
    const { x, y } = now.point;
    const side = x < EDGE_X ? -1 : x > size.width - EDGE_X ? 1 : 0;
    if (side && Date.now() - now.paged > PAGE_EVERY_MS) {
      const last = (board.get().columns.length - PER_PAGE) * width;
      pager.current?.scrollTo({ x: Math.max(0, Math.min(last, scroll.x + side * size.width)) });
      now.paged = Date.now();
    }
    const down = y > size.height - bottom - EDGE_Y ? 1 : y < HEADER + EDGE_Y ? -1 : 0;
    if (down) {
      const { index, column } = target(now.point);
      const end = Math.max(0, (shown[column.id]?.length ?? 0) * ROW + bottom - (size.height - HEADER));
      const offset = Math.max(0, Math.min(end, (scroll.y[index] ?? 0) + down * STEP_Y));
      lists.current[index]?.scrollToOffset({ offset, animated: false });
      scroll.y[index] = offset;
    }
    follow();
  };

  const stop = () => {
    if (drag.current) clearInterval(drag.current.timer);
    drag.current = undefined;
    setCard(undefined);
  };

  const pan = usePanGesture({
    activateAfterLongPress: 250,
    runOnJS: true,
    onActivate: (event) => {
      stop();
      const point = { x: event.x, y: event.y };
      const { card: found, index, row } = cardAt(point);
      if (!found || board.get().editing === found.id) return;
      const grab = { x: point.x - (index * width - scroll.x), y: point.y - (HEADER + row * ROW - (scroll.y[index] ?? 0)) };
      drag.current = { card: found, grab, from: point, point, moved: false, paged: Date.now(), timer: setInterval(tick, 16) };
      setCard(found);
      follow();
    },
    onUpdate: (event) => {
      if (!drag.current) return;
      const { from } = drag.current;
      drag.current.point = { x: event.x, y: event.y };
      drag.current.moved ||= Math.hypot(event.x - from.x, event.y - from.y) > SLOP;
      follow();
    },
    onDeactivate: (event) => {
      const now = drag.current;
      if (!now || event.canceled) return;
      if (!now.moved) return showActions({ board, card: now.card });
      const { column, row } = target(now.point);
      const position = dropPosition(board.get().cards[column.id] ?? [], shown[column.id] ?? [], now.card.id, row);
      react(() => board.move(now.card.id, column.id, position));
    },
    onFinalize: stop,
  });

  // React Native gets no press for the second tap of a quick double tap, so the edit (B3) has a recognizer of its own.
  const doubleTap = useTapGesture({
    numberOfTaps: 2,
    runOnJS: true,
    onActivate: (event) => {
      const { card: found } = cardAt({ x: event.x, y: event.y });
      if (found) react(() => board.edit(found.id));
    },
  });
  const gesture = useSimultaneousGestures(pan, doubleTap);

  const overlay = card && (
    <View pointerEvents="none" className="absolute inset-0">
      <Animated.View style={[{ position: 'absolute', width }, lineStyle]}>
        <View className="mx-2 h-0.5 rounded-full bg-brand-brand" />
      </Animated.View>
      <Animated.View style={[{ position: 'absolute', width }, ghostStyle]}>
        <View className="px-1.5 opacity-90">
          <CardFace card={card} selected />
        </View>
      </Animated.View>
    </View>
  );
  const onLayout = (event: LayoutChangeEvent) => setSize(event.nativeEvent.layout);

  return { gesture, overlay, onLayout, pager, lists, scroll, width, size };
}

export type Drag = ReturnType<typeof useDrag>;
