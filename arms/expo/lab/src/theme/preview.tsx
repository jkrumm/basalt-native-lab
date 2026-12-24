// T6: a swatch per colour role with its live value, and the type scale.
import { Text, View } from 'react-native';
import { useCSSVariable } from 'uniwind';

import { cssVariable, ROLES, TYPE_SCALE } from './tokens';

const VARIABLES = ROLES.map(cssVariable);

// Whole class names, so Tailwind finds them.
const TEXT: Record<(typeof TYPE_SCALE)[number]['id'], string> = {
  micro: 'text-micro',
  xs: 'text-xs',
  sm: 'text-sm',
  md: 'text-md',
  base: 'text-base',
  lg: 'text-lg',
  display: 'text-display',
};

export function Preview() {
  const colors = useCSSVariable(VARIABLES);

  return (
    <View className="gap-5 p-4">
      <View className="gap-3">
        <Text accessibilityRole="header" className="text-lg font-semibold text-ink-ink">
          Roles
        </Text>
        <View className="flex-row flex-wrap gap-y-3">
          {ROLES.map((role, index) => (
            <View key={role} testID={`theme-role-${role}`} className="w-1/2 flex-row items-center gap-2">
              <View className="size-6 rounded-chip border border-ink-ink-faint" style={{ backgroundColor: String(colors[index]) }} />
              <Text className="flex-1 text-xs text-ink-ink">{role}</Text>
            </View>
          ))}
        </View>
      </View>
      <View className="gap-3">
        <Text accessibilityRole="header" className="text-lg font-semibold text-ink-ink">
          Type scale
        </Text>
        {TYPE_SCALE.map(({ id, size }) => (
          <Text key={id} className={`${TEXT[id]} text-ink-ink`}>
            {id}, {size} pt
          </Text>
        ))}
      </View>
    </View>
  );
}
