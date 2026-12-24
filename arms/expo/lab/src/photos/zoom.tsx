// P2: one photo between fit and 1:1, by pinch and double tap, panned while it is larger than its page.
import { Image } from 'expo-image';
import { useCallback, useEffect, useState } from 'react';
import { PixelRatio, View } from 'react-native';
import { GestureDetector, useCompetingGestures, usePanGesture, usePinchGesture, useSimultaneousGestures, useTapGesture } from 'react-native-gesture-handler';
import Animated, { useAnimatedStyle, useSharedValue } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';

import { react } from '../port';

/** `offset` held so that a photo larger than the page pans up to its edges and a smaller one stays centred. */
function held(offset: number, shown: number, area: number): number {
  'worklet';
  const limit = Math.max(0, (shown - area) / 2);
  return Math.min(Math.max(offset, -limit), limit);
}

export function ZoomPhoto({
  uri,
  label,
  width,
  height,
  current,
  onZoomed,
}: {
  uri: string | undefined;
  label: string;
  width: number;
  height: number;
  current: boolean;
  onZoomed: (zoomed: boolean) => void;
}) {
  const [pixels, setPixels] = useState<{ width: number; height: number }>();
  const [zoomed, setZoomed] = useState(false);
  // Points per image pixel that show the whole photo, and the photo's size at that fit.
  const fit = pixels ? Math.min(width / pixels.width, height / pixels.height) : 1;
  const shown = pixels ? { width: pixels.width * fit, height: pixels.height * fit } : { width, height };
  // One image pixel on one display pixel, as a factor over fit. A small photo's 1:1 is below its fit.
  const actual = 1 / PixelRatio.get() / fit;
  const lowest = Math.min(1, actual);
  const highest = Math.max(1, actual);

  const scale = useSharedValue(1);
  const x = useSharedValue(0);
  const y = useSharedValue(0);
  const start = useSharedValue({ scale: 1, x: 0, y: 0 });

  const settle = useCallback(() => {
    const larger = scale.value > 1.001;
    setZoomed(larger);
    onZoomed(larger);
  }, [onZoomed, scale]);

  const reacted = useCallback(() => react(settle), [settle]);

  // A photo left behind comes back at fit.
  useEffect(() => {
    if (current) return;
    scale.value = 1;
    x.value = 0;
    y.value = 0;
    setZoomed(false);
  }, [current, scale, x, y]);

  const doubleTap = useTapGesture({
    numberOfTaps: 2,
    runOnJS: true,
    onActivate: () =>
      react(() => {
        scale.value = Math.abs(scale.value - actual) < 0.001 ? 1 : actual;
        x.value = 0;
        y.value = 0;
        settle();
      }),
  });

  const pinch = usePinchGesture({
    onActivate: () => {
      'worklet';
      start.value = { scale: scale.value, x: x.value, y: y.value };
    },
    onUpdate: (event) => {
      'worklet';
      scale.value = Math.min(Math.max(start.value.scale * event.scale, lowest), highest);
      x.value = held(x.value, shown.width * scale.value, width);
      y.value = held(y.value, shown.height * scale.value, height);
    },
    onDeactivate: () => {
      'worklet';
      scheduleOnRN(reacted);
    },
  });

  // Off at fit, so the drag belongs to the pages.
  const pan = usePanGesture({
    enabled: zoomed,
    onActivate: () => {
      'worklet';
      start.value = { scale: scale.value, x: x.value, y: y.value };
    },
    onUpdate: (event) => {
      'worklet';
      x.value = held(start.value.x + event.translationX, shown.width * scale.value, width);
      y.value = held(start.value.y + event.translationY, shown.height * scale.value, height);
    },
    onDeactivate: () => {
      'worklet';
      scheduleOnRN(reacted);
    },
  });

  const gesture = useCompetingGestures(doubleTap, useSimultaneousGestures(pinch, pan));
  const style = useAnimatedStyle(() => ({
    transform: [{ translateX: x.value }, { translateY: y.value }, { scale: scale.value }],
  }));

  return (
    <GestureDetector gesture={gesture}>
      <View
        accessible
        accessibilityRole="image"
        accessibilityLabel={label}
        className="items-center justify-center overflow-hidden"
        style={{ width, height }}
      >
        <Animated.View style={[shown, style]}>
          <Image
            source={uri}
            contentFit="contain"
            // 1:1 needs the file's own pixels, not a copy scaled to the view.
            allowDownscaling={false}
            onLoad={({ source }) => setPixels({ width: source.width, height: source.height })}
            style={{ flex: 1 }}
          />
        </Animated.View>
      </View>
    </GestureDetector>
  );
}
