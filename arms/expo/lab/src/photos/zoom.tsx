// P2: one photo between fit and 1:1, by pinch and double tap, panned while it is larger than its page.
import { useCallback, useEffect, useRef, useState } from 'react';
import { PixelRatio, View } from 'react-native';
import { GestureDetector, useCompetingGestures, usePanGesture, usePinchGesture, useSimultaneousGestures, useTapGesture } from 'react-native-gesture-handler';
import Animated, { useAnimatedStyle, useSharedValue, withSpring } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';

import { SPRING } from '../lab/spring';
import { react } from '../port';
import { aspects, gridEdges, ORIGINAL, thumbs } from './catalogue';
import { PHOTO_TRANSITION, PhotoImage, photoTag } from './motion';
import { useThumb } from './use-thumb';

/** `offset` held so that a photo larger than the page pans up to its edges and a smaller one stays centred. */
function held(offset: number, shown: number, area: number): number {
  'worklet';
  const limit = Math.max(0, (shown - area) / 2);
  return Math.min(Math.max(offset, -limit), limit);
}

export function ZoomPhoto({
  id,
  label,
  width,
  height,
  current,
  onZoomed,
  onPlaced,
}: {
  id: string;
  label: string;
  width: number;
  height: number;
  current: boolean;
  onZoomed: (zoomed: boolean) => void;
  /** The current page's shared element is laid out. */
  onPlaced: () => void;
}) {
  const [pixels, setPixels] = useState<{ width: number; height: number }>();
  const [zoomed, setZoomed] = useState(false);
  // Read when the queue picks the request: the page on show goes first.
  const onShow = useRef(current);
  onShow.current = current;
  const uri = useThumb(id, ORIGINAL, () => onShow.current);
  // The grid's thumbnail is on screen until the photo's own file is: SH7 moves it.
  const grid = gridEdges.get(id);
  // Points per image pixel that show the whole photo, and the photo's size at that fit.
  const fit = pixels ? Math.min(width / pixels.width, height / pixels.height) : 1;
  // SH7: the moving photo heads for this frame before the file has loaded, so the grid's aspect stands in until then;
  // without it the photo grows to the whole page and shrinks back.
  const aspect = pixels ? pixels.width / pixels.height : (aspects.get(id) ?? width / height);
  const shown = { width: Math.min(width, height * aspect), height: Math.min(height, width / aspect) };
  // One image pixel on one display pixel, as a factor over fit. A small photo's 1:1 is below its fit.
  const actual = 1 / PixelRatio.get() / fit;
  const lowest = Math.min(1, actual);
  const highest = Math.max(1, actual);

  const scale = useSharedValue(1);
  const x = useSharedValue(0);
  const y = useSharedValue(0);
  const start = useSharedValue({ scale: 1, x: 0, y: 0 });
  // The scale the viewer is going to: a spring's target, not its scale mid-flight.
  const goal = useSharedValue(1);

  const settle = useCallback(
    (next: number) => {
      const larger = next > 1.001;
      setZoomed(larger);
      onZoomed(larger);
    },
    [onZoomed],
  );

  const reacted = useCallback(() => react(() => settle(goal.value)), [goal, settle]);

  // A photo left behind comes back at fit.
  useEffect(() => {
    if (current) return;
    goal.value = 1;
    scale.value = 1;
    x.value = 0;
    y.value = 0;
    setZoomed(false);
  }, [current, goal, scale, x, y]);

  const doubleTap = useTapGesture({
    numberOfTaps: 2,
    runOnJS: true,
    onActivate: () =>
      react(() => {
        // SH6: the reset springs to fit or to 1:1, and the pan back to the centre; the goal decides the next step.
        const next = Math.abs(goal.value - actual) < 0.001 ? 1 : actual;
        goal.value = next;
        scale.value = withSpring(next, SPRING);
        x.value = withSpring(0, SPRING);
        y.value = withSpring(0, SPRING);
        settle(next);
      }),
  });

  const pinch = usePinchGesture({
    onActivate: () => {
      'worklet';
      start.value = { scale: goal.value, x: x.value, y: y.value };
    },
    onUpdate: (event) => {
      'worklet';
      goal.value = Math.min(Math.max(start.value.scale * event.scale, lowest), highest);
      scale.value = goal.value;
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
        {/* SH7: the current page's image is the shared element; the zoom transform lies around it. */}
        <Animated.View style={style}>
          <PhotoImage
            sharedTransitionTag={current ? photoTag(id) : undefined}
            sharedTransitionStyle={PHOTO_TRANSITION}
            source={uri}
            placeholder={grid === undefined ? undefined : thumbs.peek(id, grid)}
            placeholderContentFit="contain"
            contentFit="contain"
            // 1:1 needs the file's own pixels, not a copy scaled to the view.
            allowDownscaling={false}
            onLoad={({ source }) => setPixels({ width: source.width, height: source.height })}
            onLayout={current ? onPlaced : undefined}
            style={shown}
          />
        </Animated.View>
      </View>
    </GestureDetector>
  );
}
