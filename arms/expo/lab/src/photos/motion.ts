// SH6 and SH7: the one spring of lab/spring.ts as reanimated's springs, and the shared element of a grid cell and the viewer.
import { SharedTransition, ZoomIn, ZoomOut } from 'react-native-reanimated';

import { SPRING } from '../lab/spring';

/** The tag of a photo's shared element: the grid cell and the viewer's current page carry it at once. */
export const photoTag = (id: string) => `photo-${id}`;

export const PHOTO_TRANSITION = SharedTransition.springify().damping(SPRING.damping).stiffness(SPRING.stiffness).mass(SPRING.mass);

/** The selection mark springs in and out of its cell. */
export const SELECT_ENTER = ZoomIn.springify().damping(SPRING.damping).stiffness(SPRING.stiffness).mass(SPRING.mass);
export const SELECT_EXIT = ZoomOut.springify().damping(SPRING.damping).stiffness(SPRING.stiffness).mass(SPRING.mass);
