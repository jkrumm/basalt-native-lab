// SH1: the system tab bar with the four screens, each in its own stack for its navigation bar (SH2).
import { createBottomTabNavigator, createStackNavigator, NavigationContainer, type TabBarSymbol } from 'nitro-ui-navigation'
import type { ComponentType } from 'react'
import { Detail } from './detail'
import { Contents } from './reader/contents'
import { Hello } from './hello'
import { SCREENS, type LabScreen } from './launch'
import { Board } from './pages/board'
import { Info } from './pages/info'
import { Photos } from './pages/photos'
import { Reader } from './pages/reader'
import { Search } from './pages/search'
import { Theme } from './pages/theme'
import { Viewer } from './pages/viewer'
import { HELLO, port, PresentedSignal } from './port'
import type { Routes } from './routes'
import { useSolidBars, useTheme } from './theme/use'

const SCREEN: Record<LabScreen, { title: string; symbol: TabBarSymbol['sfSymbol']; page: ComponentType }> = {
  photos: { title: 'Photos', symbol: 'photo.on.rectangle', page: Photos },
  board: { title: 'Board', symbol: 'rectangle.split.3x1', page: Board },
  reader: { title: 'Reader', symbol: 'book', page: Reader },
  theme: { title: 'Theme', symbol: 'paintpalette', page: Theme },
}

function stackOf(screen: LabScreen) {
  const Stack = createStackNavigator<Record<LabScreen | 'Viewer', undefined>>()
  const Page = HELLO ? () => <Hello screen={screen} /> : SCREEN[screen].page
  return function ScreenStack() {
    return (
      <Stack.Navigator>
        <Stack.Screen name={screen} component={Page} options={{ title: SCREEN[screen].title }} />
        {screen === 'photos' && !HELLO && <Stack.Screen name="Viewer" component={Viewer} options={{ title: 'Photo' }} />}
      </Stack.Navigator>
    )
  }
}

const stacks = SCREENS.map((name) => ({ name, component: stackOf(name) }))
const Tab = createBottomTabNavigator<Record<LabScreen, undefined>>()
const Root = createStackNavigator<Routes>()

function Tabs() {
  const theme = useTheme()
  return (
    <Tab.Navigator initialRouteName={port.launch.goto ?? 'photos'} screenOptions={{ tabBarActiveTintColor: theme.accent }}>
      {stacks.map(({ name, component }) => (
        <Tab.Screen key={name} name={name} component={component} options={{ title: SCREEN[name].title, tabBarIcon: { sfSymbol: SCREEN[name].symbol } }} />
      ))}
    </Tab.Navigator>
  )
}

export function App() {
  useSolidBars()
  return (
    <NavigationContainer>
      <Root.Navigator>
        <Root.Screen name="Tabs" component={Tabs} options={{ headerShown: false }} />
        <Root.Screen name="Detail" component={Detail} options={{ title: 'Details', presentation: 'modal', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }} />
        <Root.Screen name="Info" component={Info} options={{ title: 'Photo Info', presentation: 'modal', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }} />
        <Root.Screen name="Search" component={Search} options={{ title: 'Search Cards', presentation: 'modal', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }} />
        <Root.Screen name="Contents" component={Contents} options={{ title: 'Contents', presentation: 'modal', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }} />
      </Root.Navigator>
      <PresentedSignal />
    </NavigationContainer>
  )
}
