// Serve single byte ranges so browsers can seek and resume across languages.
// Only the four short demo films are routed through this worker.
export default {
  async fetch(request, env) {
    const response = await env.ASSETS.fetch(request)
    if (response.status !== 200 || !response.headers.get('Content-Type')?.startsWith('video/mp4')) {
      return response
    }
    const headers = new Headers(response.headers)
    headers.set('Accept-Ranges', 'bytes')
    const full = () => new Response(response.body, {headers})
    const range = /^bytes=(\d*)-(\d*)$/i.exec(request.headers.get('Range') || '')
    const validator = request.headers.get('If-Range')
    if (request.method !== 'GET' || !range || !(range[1] || range[2]) ||
        (validator && validator !== headers.get('ETag'))) return full()

    // The static asset binding can stream a film without Content-Length.
    const length = Number(headers.get('Content-Length'))
    const buffer = length ? null : await response.arrayBuffer()
    const size = buffer?.byteLength ?? length
    const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]))
    const end = range[1] && range[2] ? Math.min(size - 1, Number(range[2])) : size - 1
    if (start > end) {
      if (!buffer) await response.body.cancel()
      return new Response(null, {status: 416, headers: {'Content-Range': 'bytes */' + size}})
    }
    headers.set('Content-Range', `bytes ${start}-${end}/${size}`)
    headers.set('Content-Length', String(end - start + 1))
    const body = start === 0 && end === size - 1
      ? buffer ?? response.body
      : new Uint8Array(buffer ?? await response.arrayBuffer(), start, end - start + 1)
    return new Response(body, {status: 206, headers})
  }
}
