import assert from 'node:assert/strict'
import test from 'node:test'
import worker from './video-worker.mjs'

for (const withLength of [true, false]) {
  test('Serve MP4 byte ranges ' + (withLength ? 'with' : 'without') + ' Content-Length', async () => {
    const headers = new Headers({'Content-Type': 'video/mp4', ETag: '"current"'})
    if (withLength) headers.set('Content-Length', '10')
    const env = {ASSETS: {fetch: () => new Response('0123456789', {headers})}}
    for (const [range, status, expected, contentRange] of [
      ['0-1', 206, '01', 'bytes 0-1/10'],
      ['2-4', 206, '234', 'bytes 2-4/10'],
      ['-2', 206, '89', 'bytes 8-9/10'],
      ['8-', 206, '89', 'bytes 8-9/10'],
      ['0-', 206, '0123456789', 'bytes 0-9/10'],
      ['10-', 416, '', 'bytes */10'],
      ['0-1,4-5', 200, '0123456789', null]
    ]) {
      const request = new Request('https://example.org/movie.mp4', {headers: {Range: 'bytes=' + range}})
      const result = await worker.fetch(request, env)
      assert.equal(result.status, status)
      assert.equal(result.headers.get('Content-Range'), contentRange)
      assert.equal(await result.text(), expected)
    }
  })
}
