/** Reader (SPEC R1 to R6): the chart, the chapters under it, the contents beside and the find bar over them. */
import { useQuery } from '@tanstack/react-query'
import { createFileRoute } from '@tanstack/react-router'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { Search } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { host } from '../../lab/commands'
import { react, signpost } from '../../lab/port'
import { readerChaptersQuery } from '../../queries/reader'
import { ReaderChart } from '../reader/-chart'
import { Contents } from '../reader/-contents'
import { ReaderDocument } from '../reader/-document'
import { FindBar } from '../reader/-find'

export const Route = createFileRoute('/_app/reader')({
  component: ReaderScreen,
})

const ready = () => signpost('ready')

function ReaderScreen() {
  const chapters = useQuery(readerChaptersQuery)
  const containerRef = useRef<HTMLDivElement>(null)
  // 0 is closed; every further find command focuses the open bar again.
  const [find, setFind] = useState(0)
  const openFind = () => setFind((n) => n + 1)
  useEffect(() => {
    host.reader = () => openFind()
    return () => {
      host.reader = () => {}
    }
  }, [])

  return (
    <Page>
      <PageBar title="Reader" actions={[{ id: 'find', label: 'Find', icon: Search, onClick: () => react(openFind) }]} />
      {find > 0 ? <FindBar containerRef={containerRef} focusRequest={find} onClose={() => setFind(0)} /> : null}
      <ReaderChart />
      {chapters.isError ? <EmptyState title="No document" cause={chapters.error.message} /> : null}
      {chapters.data ? (
        <ReaderDocument chapters={chapters.data} containerRef={containerRef} onReady={ready} />
      ) : null}
      {/* Toc reads the container once, on mount: mounted with the document, never before it. */}
      {chapters.data ? <Contents containerRef={containerRef} /> : null}
    </Page>
  )
}
