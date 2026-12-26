// Plays the clip in a <video> element and pulls a frame into a canvas: H.264 first, then the same clip as VP9.
export async function probe() {
  const tester = document.createElement('video')
  const lines = [
    `canPlayType H.264: ${tester.canPlayType('video/mp4; codecs="avc1.42E01E"') || 'no'}`,
    `canPlayType VP9: ${tester.canPlayType('video/webm; codecs="vp9"') || 'no'}`,
  ]
  let png = null
  let ok = false
  for (const file of ['clip.mp4', 'clip.webm']) {
    const video = Object.assign(document.createElement('video'), { muted: true, playsInline: true })
    video.src = URL.createObjectURL(await (await fetch(file)).blob())
    document.body.append(video)
    try {
      await video.play()
      await new Promise((resolve, reject) => {
        video.ontimeupdate = () => video.currentTime > 0.3 && resolve()
        setTimeout(() => reject(new Error('no playback within 8 s')), 8000)
      })
    } catch (error) {
      lines.push(`${file} did not play: ${error.message}`)
      continue
    }
    const canvas = Object.assign(document.createElement('canvas'), { width: video.videoWidth, height: video.videoHeight })
    canvas.getContext('2d').drawImage(video, 0, 0)
    png = canvas.toDataURL()
    ok = true
    lines.push(`${file} played to ${video.currentTime.toFixed(2)} s; frame ${canvas.width}x${canvas.height}`)
  }
  return { lines, png, ok }
}
