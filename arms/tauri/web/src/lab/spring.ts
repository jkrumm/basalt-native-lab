/**
 * SPEC SH6: the one spring, response 0.35 s and damping fraction 0.85, as motion/react's physics pair (mass 1).
 * SwiftUI's definition: stiffness = (2π / response)², damping = 4π · fraction / response.
 */
const RESPONSE = 0.35
const FRACTION = 0.85

export const SPRING = {
  type: 'spring',
  stiffness: ((2 * Math.PI) / RESPONSE) ** 2,
  damping: (4 * Math.PI * FRACTION) / RESPONSE,
  mass: 1,
} as const
