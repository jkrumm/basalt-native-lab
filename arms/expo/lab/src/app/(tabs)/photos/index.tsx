// P1 to P6: the grid of the whole catalogue; a tap opens the viewer, in select mode it toggles.
import { router, Stack, useFocusEffect } from 'expo-router';
import { useCallback, useEffect, useReducer, useRef } from 'react';
import { Pressable, Text, View } from 'react-native';

import { search, useVisiblePhotos } from '../../../photos/catalogue';
import { PhotoGrid } from '../../../photos/grid';
import { NO_SELECTION, selectionReducer } from '../../../photos/selection';
import { HelloScreen } from '../../../lab/hello';
import { HELLO, port, react, ready } from '../../../port';
import { focused } from '../../../screen-page';
import { SEARCH } from '../../../screen-stack';

/** `lab.ready` waits for this many thumbnails on screen. */
const READY_CELLS = 20;

export default function PhotosRoute() {
  return HELLO ? <HelloScreen screen="photos" /> : <Photos />;
}

function Photos() {
  const photos = useVisiblePhotos();
  const [selection, dispatch] = useReducer(selectionReducer, NO_SELECTION);
  const selecting = useRef(selection.selecting);
  selecting.current = selection.selecting;
  const loaded = useRef(new Set<string>());
  const content = useRef(false);
  const count = useRef(photos.length);
  count.current = photos.length;

  const signal = useCallback(() => {
    if (content.current) return;
    content.current = true;
    ready('photos');
  }, []);

  useFocusEffect(
    useCallback(() => {
      focused();
      // Back on the screen, the cells on show are still loaded.
      if (content.current) ready('photos');
    }, []),
  );

  // Nothing to wait for: an empty grid is its content.
  useEffect(() => {
    if (photos.length === 0 && port.lab) signal();
  }, [photos.length, signal]);

  const onLoad = useCallback(
    (id: string) => {
      if (content.current) return;
      loaded.current.add(id);
      if (loaded.current.size >= Math.min(READY_CELLS, count.current)) signal();
    },
    [signal],
  );

  // Opening the viewer is answered by its mount and closing it by the grid's focus: one reaction per tap.
  const onPress = useCallback((id: string) => {
    if (selecting.current) react(() => dispatch({ type: 'toggle', id }));
    else router.push(`/photo/${id}`);
  }, []);

  return (
    <View className="flex-1 bg-surface-canvas">
      <Stack.Screen
        options={{
          title: selection.selecting ? `${selection.ids.size} selected` : 'Photos',
          headerSearchBarOptions: {
            ...SEARCH,
            onChangeText: (event) => react(() => search(event.nativeEvent.text)),
            onCancelButtonPress: () => react(() => search('')),
          },
          headerLeft: () => (
            <Pressable
              testID="photos-select"
              accessibilityRole="button"
              className="h-9 justify-center px-2"
              onPress={() => react(() => dispatch({ type: 'mode' }))}
            >
              <Text className="text-base text-ink-ink">{selection.selecting ? 'Done' : 'Select'}</Text>
            </Pressable>
          ),
        }}
      />
      {port.lab ? (
        <PhotoGrid photos={photos} selected={selection.ids} onPress={onPress} onLoad={onLoad} />
      ) : (
        <Text className="p-6 text-base text-ink-ink">Can’t open the lab: {port.failure}</Text>
      )}
    </View>
  );
}
