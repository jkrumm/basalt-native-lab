/** Photos: the screen row fills this page; the shell row leaves the frame and the port hook. */
import { createFileRoute } from '@tanstack/react-router'
import { EmptyState, Page, PageBar } from 'basalt-ui/page'
import { useLabReady } from '../../lab/port'

export const Route = createFileRoute('/_app/photos')({
  component: PhotosScreen,
})

function PhotosScreen() {
  useLabReady('photos')
  return (
    <Page>
      <PageBar title="Photos" />
      <EmptyState title="Not built yet" cause="This screen is built by its own plan row." />
    </Page>
  )
}
