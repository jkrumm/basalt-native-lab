// Plays the clip in a <video> element and pulls a frame into a canvas: H.264 first, then the same clip as VP9.
export async function probe() {
  const tester = document.createElement('video')
  const lines = [
    `canPlayType H.264: ${tester.canPlayType('video/mp4; codecs="avc1.42E01E"') || 'no'}`,
    `canPlayType VP9: ${tester.canPlayType('video/webm; codecs="vp9"') || 'no'}`,
  ]
  // WebCodecs asks the codec itself, with no element and no window involved.
  for (const [name, codec] of [['H.264', 'avc1.42E01E'], ['VP9', 'vp09.00.10.08']]) {
    const answer = await VideoDecoder.isConfigSupported({ codec, codedWidth: 160, codedHeight: 96 })
    lines.push(`VideoDecoder supports ${name}: ${answer.supported}`)
  }
  lines.push(`document.visibilityState: ${document.visibilityState}`)
  let png = null
  let ok = false
  for (const file of ['clip.mp4', 'clip.webm']) {
    const video = Object.assign(document.createElement('video'), { muted: true, playsInline: true })
    video.src = URL.createObjectURL(await (await fetch(file)).blob())
    document.body.append(video)
    try {
      // play() itself can stay pending for a source the engine cannot decode, so one deadline covers both.
      await Promise.race([
        video.play().then(() => new Promise((resolve) => (video.ontimeupdate = () => video.currentTime > 0.3 && resolve()))),
        new Promise((_, reject) => setTimeout(() => reject(new Error('no playback within 8 s')), 8000)),
      ])
      ok = true
      lines.push(`${file} played to ${video.currentTime.toFixed(2)} s; frame ${video.videoWidth}x${video.videoHeight}`)
    } catch (error) {
      // Playback needs a running compositor, which a locked console may not give; a seek only needs the decoder.
      const decoded = await Promise.race([
        new Promise((resolve) => {
          video.onseeked = () => resolve(true)
          video.currentTime = 0.5
        }),
        new Promise((resolve) => setTimeout(() => resolve(false), 8000)),
      ])
      lines.push(`${file}: readyState ${video.readyState}, networkState ${video.networkState}, error ${video.error?.message ?? 'none'}, paused ${video.paused}`)
      lines.push(`${file} did not play: ${error.message}; seek ${decoded && video.videoWidth ? `decoded a ${video.videoWidth}x${video.videoHeight} frame` : 'decoded nothing'}`)
      if (!decoded || !video.videoWidth) continue
      ok = true
    }
    video.pause()
    const canvas = Object.assign(document.createElement('canvas'), { width: video.videoWidth, height: video.videoHeight })
    try {
      canvas.getContext('2d').drawImage(video, 0, 0)
      png ??= canvas.toDataURL()
    } catch (error) {
      lines.push(`${file}: the frame cannot be read back from a canvas (${error.name})`)
    }
  }
  return { lines, png, ok }
}
