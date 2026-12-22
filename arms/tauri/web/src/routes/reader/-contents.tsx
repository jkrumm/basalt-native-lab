/** SPEC R6: the contents, read off the document's headings by `Toc`: chapters and their sections. */
import { PageAside, Toc } from 'basalt-ui/page'
import type { RefObject } from 'react'
import { react } from '../../lab/port'

const LEVELS = [2, 3] as const

export function Contents({ containerRef }: { containerRef: RefObject<HTMLDivElement | null> }) {
  return (
    <PageAside title="Contents" dock="always" width={280}>
      <Toc containerRef={containerRef} levels={LEVELS} title="Chapters and sections" onNavigate={() => react(() => {})} />
    </PageAside>
  )
}
