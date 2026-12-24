// R3: the series as a line with its axes; a finger held on it reads out the day.
import { useState } from 'react';
import { Text, View } from 'react-native';
import { useAnimatedReaction } from 'react-native-reanimated';
import { Circle, matchFont } from 'react-native-skia';
import { scheduleOnRN } from 'react-native-worklets';
import { useCSSVariable } from 'uniwind';
import { CartesianChart, Line, useChartPressState } from 'victory-native';

import { dayLabel, monthLabel, type Day } from './series';

export function SeriesChart({ days }: { days: Day[] }) {
  const [ink, muted, grid, line] = useCSSVariable([
    '--color-ink-ink',
    '--color-ink-ink-muted',
    '--color-ink-ink-faint',
    '--color-viz-line',
  ]).map(String);
  const [font] = useState(() => matchFont({ fontFamily: 'Helvetica', fontSize: 11 }));
  const { state, isActive } = useChartPressState({ x: 0, y: { value: 0 } });
  const [index, setIndex] = useState(-1);
  useAnimatedReaction(
    () => state.matchedIndex.value,
    (next) => scheduleOnRN(setIndex, next),
  );
  const read = isActive ? days[index] : undefined;

  return (
    <View testID="reader-chart" className="px-4 pt-2">
      <Text className="text-sm text-ink-ink-muted">
        {read ? `${dayLabel(read.day)}  ${read.value.toFixed(2)}` : 'Hold the chart to read a day'}
      </Text>
      <View className="h-48">
        <CartesianChart
          data={days}
          xKey="day"
          yKeys={['value']}
          chartPressState={state}
          xAxis={{ font, labelColor: muted, lineColor: grid, tickCount: 6, formatXLabel: monthLabel }}
          yAxis={[{ font, labelColor: muted, lineColor: grid, tickCount: 4 }]}
        >
          {({ points }) => (
            <>
              <Line points={points.value} color={line} strokeWidth={2} />
              {isActive ? <Circle cx={state.x.position} cy={state.y.value.position} r={5} color={ink} /> : null}
            </>
          )}
        </CartesianChart>
      </View>
    </View>
  );
}
