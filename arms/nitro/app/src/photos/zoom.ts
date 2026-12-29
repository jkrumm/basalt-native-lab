// The module's own zoom view as a NitroUI component.
import { LabZoom } from 'app-labnative'
import { registerView, viewPropsSetters, type ViewProps } from 'nitro-ui-renderer'

type ZoomProps = Pick<ViewProps, 'layout'> & { path?: string }

declare module 'nitro-ui-renderer' {
  interface ViewDefinitionMap {
    LabZoom: { view: LabZoom; props: ZoomProps }
  }
}

export const Zoom = registerView('LabZoom', () => new LabZoom(), {
  layout: viewPropsSetters.layout,
  path: (view, path) => {
    view.path = path
  },
})
