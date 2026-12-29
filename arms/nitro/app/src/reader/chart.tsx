// R3: the series on a tgfx canvas with its axes; a finger held on it reads out the day. NitroUI has no chart library.
import { GestureRecognizerState, LongPressGestureRecognizer, Text, useViewSize, View, type ViewRef } from 'nitro-ui-renderer'
import { Canvas, Circle, Group, Path } from 'nitro-ui-tgfx'
import { useMemo, useRef, useState } from 'react'
import { react } from '../port'
import type { Theme } from '../theme/use'
import { dayAt, linePath, months, scale, type Day } from './series'

const HEIGHT = 180
const AXIS = 36
const PAD = 6

export function SeriesChart({ days, theme }: { days: readonly Day[]; theme: Theme }) {
  const { ref, size } = useViewSize()
  const [index, setIndex] = useState(-1)
  const box = { width: Math.max((size?.width ?? 0) - AXIS - PAD * 2, 1), height: HEIGHT - PAD * 2 }
  const width = useRef(box.width)
  width.current = box.width

  const hold = useMemo(() => {
    const press = new LongPressGestureRecognizer()
    press.minimumPressDuration = 0.15
    press.onLongPress = (recognizer, view) => {
      const { state } = recognizer
      const held = state === GestureRecognizerState.Began || state === GestureRecognizerState.Changed
      // The last day read stays when the finger lifts.
      if (held) react(() => setIndex(dayAt(recognizer.location(view).x - PAD, width.current, days.length)))
    }
    return [press]
  }, [days])

  const { low, high, x, y } = scale(days, box)
  const ticks = [0, 1, 2, 3].map((step) => low + ((high - low) * step) / 3)
  const grid = ticks.map((value) => `M0 ${(y(value) + PAD).toFixed(1)} h${(box.width + PAD * 2).toFixed(1)}`).join(' ')
  const day = days[index]

  return (
    <View layout={{ paddingBottom: 12 }}>
      <Text numberOfLines={1} fontSize={13} color={theme.muted}>
        {day ? `${day.date}  ${day.value.toFixed(2)}` : 'Hold the chart to read a day'}
      </Text>
      <View ref={ref as (view: ViewRef | null) => void} layout={{ flexDirection: 'row', height: HEIGHT, marginTop: 8 }}>
        <View gestureRecognizers={hold} layout={{ width: box.width + PAD * 2, height: HEIGHT }}>
          <Canvas layout={{ width: box.width + PAD * 2, height: HEIGHT }}>
            <Path path={grid} color={theme.faint} style="stroke" strokeWidth={0.5} />
            <Group transform={[{ translateX: PAD }, { translateY: PAD }]}>
              <Path path={linePath(days, box)} color={theme.role('viz.chart-1')} style="stroke" strokeWidth={1.5} />
            </Group>
            {day ? <Circle cx={x(index) + PAD} cy={y(day.value) + PAD} r={4} color={theme.ink} /> : null}
          </Canvas>
        </View>
        {ticks.map((value) => (
          <Text key={value} numberOfLines={1} fontSize={11} color={theme.muted} layout={{ position: 'absolute', right: 0, top: y(value) + PAD - 7 }}>
            {value.toFixed(0)}
          </Text>
        ))}
      </View>
      <View layout={{ height: 16 }}>
        {months(days)
          .filter((_, i) => i % 2 === 0)
          .map((month) => (
            <Text key={month.index} numberOfLines={1} fontSize={11} color={theme.muted} layout={{ position: 'absolute', left: x(month.index) + PAD }}>
              {month.label}
            </Text>
          ))}
      </View>
    </View>
  )
}
