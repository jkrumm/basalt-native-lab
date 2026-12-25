// P1 and P5: the whole catalogue in a FlashList, the column count from the window's width.
import { FlashList, type FlashListRef, type ListRenderItem } from '@shopify/flash-list';
import { memo, useCallback, useMemo, useRef, type RefObject } from 'react';
import { PixelRatio, Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import Animated, { SharedTransitionBoundary } from 'react-native-reanimated';

import type { Photo } from '../core';
import { aspects, gridEdges } from './catalogue';
import { columnsFor, GAP } from './layout';
import { PhotoImage, photoTag, PHOTO_TRANSITION, SELECT_ENTER, SELECT_EXIT } from './motion';
import { edge } from './thumbs';
import { useThumb } from './use-thumb';

const Cell = memo(function Cell({
  photo,
  size,
  selected,
  onPress,
  onLoad,
  index,
  list,
}: {
  photo: Photo;
  index: number;
  list: RefObject<FlashListRef<Photo> | null>;
  size: number;
  selected: boolean;
  onPress: (id: string) => void;
  onLoad: (id: string) => void;
}) {
  const px = edge(size, PixelRatio.get());
  gridEdges.set(photo.id, px);
  // The cells on screen are asked for first, the overscan after them (spec/comparability.md).
  const uri = useThumb(photo.id, px, () => {
    const shown = list.current?.computeVisibleIndices();
    return !shown || (index >= shown.startIndex && index <= shown.endIndex);
  });

  return (
    <Pressable
      testID={`photos-cell-${photo.id}`}
      accessibilityRole="imagebutton"
      accessibilityLabel={photo.title}
      accessibilityState={{ selected }}
      onPress={() => onPress(photo.id)}
      style={{ width: size, height: size, marginBottom: GAP }}
    >
      {/* SH7: the viewer's current page shares this tag, so the frame moves from the cell into the viewer and back. */}
      <PhotoImage
        sharedTransitionTag={photoTag(photo.id)}
        sharedTransitionStyle={PHOTO_TRANSITION}
        source={uri}
        recyclingKey={photo.id}
        contentFit="cover"
        onLoad={({ source }) => {
          aspects.set(photo.id, source.width / source.height);
          onLoad(photo.id);
        }}
        style={{ flex: 1 }}
      />
      {/* SH6: the mark springs in and out with the selection. */}
      {selected ? (
        <Animated.View entering={SELECT_ENTER} exiting={SELECT_EXIT} style={StyleSheet.absoluteFill}>
          <View className="flex-1 items-end justify-end border-4 border-brand-brand p-1">
            <View className="size-5 items-center justify-center rounded-full bg-brand-brand-fill">
              <Text className="text-xs font-bold text-brand-on-brand">✓</Text>
            </View>
          </View>
        </Animated.View>
      ) : null}
    </Pressable>
  );
});

export function PhotoGrid({
  photos,
  selected,
  onPress,
  onLoad,
}: {
  photos: Photo[];
  selected: ReadonlySet<string>;
  onPress: (id: string) => void;
  onLoad: (id: string) => void;
}) {
  const { width } = useWindowDimensions();
  const columns = columnsFor(width);
  const size = (width - GAP * (columns - 1)) / columns;
  const extra = useMemo(() => ({ selected, size }), [selected, size]);
  const list = useRef<FlashListRef<Photo>>(null);

  const renderItem: ListRenderItem<Photo> = useCallback(
    ({ item, index }) => (
      // Every column is one equal share of the row; the cell sits where its gaps fall.
      <View style={{ paddingLeft: ((index % columns) * GAP) / columns }}>
        <Cell
          photo={item}
          size={size}
          selected={selected.has(item.id)}
          onPress={onPress}
          onLoad={onLoad}
          index={index}
          list={list}
        />
      </View>
    ),
    [columns, size, selected, onPress, onLoad],
  );

  return (
    // SH7: always active. The viewer's boundary lies above it and wins while it is active.
    <SharedTransitionBoundary isActive>
      <FlashList
        ref={list}
        key={columns}
        testID="photos-grid"
        data={photos}
        numColumns={columns}
        renderItem={renderItem}
        keyExtractor={(photo) => photo.id}
        extraData={extra}
        contentInsetAdjustmentBehavior="automatic"
      />
    </SharedTransitionBoundary>
  );
}
