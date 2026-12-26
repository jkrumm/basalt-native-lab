/**
 * The app's ONE navigation declaration: the four screens of SPEC SH1 and Due (C2). Keep it a LEAF module: it must never import
 * `routeTree.gen` or `routes/__root.tsx`. The first four items are also `Mod+1` to `Mod+4`.
 */
import { linkOptions } from '@tanstack/react-router'
import { defineNav } from 'basalt-ui/router'
import { BookOpen, CalendarClock, Columns3, Images, Palette } from 'lucide-react'

export const NAV = defineNav({
  sections: [
    {
      id: 'screens',
      label: 'Basalt Lab',
      items: [
        { id: 'photos', label: 'Photos', icon: Images, link: linkOptions({ to: '/photos' }) },
        { id: 'board', label: 'Board', icon: Columns3, link: linkOptions({ to: '/board' }) },
        { id: 'reader', label: 'Reader', icon: BookOpen, link: linkOptions({ to: '/reader' }) },
        { id: 'theme', label: 'Theme', icon: Palette, link: linkOptions({ to: '/theme' }) },
        { id: 'due', label: 'Due', icon: CalendarClock, link: linkOptions({ to: '/due' }) },
      ],
    },
  ],
})
