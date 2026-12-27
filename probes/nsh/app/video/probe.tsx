// The Video element is the platform's player.
import { Video } from "nsh";
import type { Say } from "../App";
import clip from "./clip.mp4";

export function VideoItem(props: { say: Say }) {
  return (
    <Video
      src={clip}
      muted
      style={{ width: 320, height: 192 }}
      onLoad={() => props.say("Video loaded the clip")}
      onError={() => props.say("Video failed to load")}
    />
  );
}
