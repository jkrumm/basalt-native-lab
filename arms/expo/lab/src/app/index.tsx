import { Redirect } from 'expo-router';

import { port } from '../port';

export default function Start() {
  return <Redirect href={`/${port.launch.goto ?? 'photos'}`} />;
}
