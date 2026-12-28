/** SPEC R3: the daily series as one line, with the axis and the hover readout the part ships. */
import { useQuery } from '@tanstack/react-query'
import { useFormat } from 'basalt-ui'
import { ChartCard, Lines } from 'basalt-ui/charts'
import series from '../../basalt.tokens'
import { readerSeriesQuery } from '../../queries/reader'

export function ReaderChart() {
  const points = useQuery(readerSeriesQuery)
  const format = useFormat()
  return (
    <ChartCard
      title="Daily series"
      phase={points}
      chart={(box) => (
        <Lines
          height={box.height}
          label="Line chart of the daily series, one value per day"
          data={points.data!}
          x={{ value: (p) => p.day, format: (day) => format.date(day as Date) }}
          series={[
            {
              mark: 'line',
              key: 'value',
              label: 'Value',
              color: series.series.reader.value,
              y: (p) => p.value,
            },
          ]}
        />
      )}
    />
  )
}
