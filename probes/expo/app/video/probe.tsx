// Video: expo-video (AVPlayer underneath).
import { useVideoPlayer, VideoView } from "expo-video";
import { useEffect } from "react";

import { Probe } from "../modules/probe";
import type { Props } from "../App";

export default function Video({ say }: Props) {
  const player = useVideoPlayer(`file://${Probe.fixtures}/clip.mp4`, (p) => {
    p.loop = true;
    p.play();
  });
  useEffect(() => {
    const timer = setTimeout(() => {
      say(`status ${player.status}, position ${player.currentTime.toFixed(2)} s of ${player.duration.toFixed(2)} s`);
    }, 2500);
    return () => clearTimeout(timer);
  }, [player, say]);
  return <VideoView player={player} style={{ width: 320, height: 192 }} />;
}
