import assert from 'node:assert/strict'
import { execFileSync, spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { once } from 'node:events'
import { mkdir, readdir, readFile } from 'node:fs/promises'
import { createServer } from 'node:net'
import { join } from 'node:path'
import { setTimeout as delay } from 'node:timers/promises'

const [resources, scratch] = process.argv.slice(2)
const host = '127.0.0.1'
const cueCommands = []
const sockets = new Set()
let moduleConnected = false

function frame(message) {
  const body = Buffer.from(JSON.stringify(message))
  const header = Buffer.from('pxr1\0\0\0\0')
  header.writeUInt32LE(body.length, 4)
  return Buffer.concat([header, body])
}

const pixera = createServer(socket => {
  sockets.add(socket)
  socket.on('close', () => sockets.delete(socket))
  socket.on('error', () => socket.destroy())
  let pending = Buffer.alloc(0)
  socket.on('data', chunk => {
    pending = Buffer.concat([pending, chunk])
    while (pending.length >= 8) {
      assert.equal(pending.toString('ascii', 0, 4), 'pxr1')
      const end = 8 + pending.readUInt32LE(4)
      if (pending.length < end) break
      const request = JSON.parse(pending.toString('utf8', 8, end))
      pending = pending.subarray(end)
      moduleConnected = true
      if (request.method === 'Pixera.Timelines.Cue.apply') cueCommands.push(request)
      const result = request.method === 'Pixera.Utility.getApiRevision' ? 367 : []
      socket.write(frame({ jsonrpc: '2.0', id: request.id, result }))
    }
  })
})

async function listen(server) {
  await once(server.listen(0, host), 'listening')
  return server.address().port
}

async function until(probe, description, timeout = 15_000) {
  const deadline = Date.now() + timeout
  while (Date.now() < deadline) {
    const result = await probe()
    if (result) return result
    await delay(100)
  }
  throw new Error(description)
}

let companion
let websocket
let log = ''
try {
  const pixeraPort = await listen(pixera)
  const reservation = createServer()
  const companionPort = await listen(reservation)
  await once(reservation.close(), 'close')
  const origin = `http://${host}:${companionPort}`
  const config = join(scratch, 'isolated-companion')
  await mkdir(config)
  const pages = execFileSync(join(scratch, 'smoke'), ['--companion-fixture', scratch, String(pixeraPort)],
    { encoding: 'utf8' }).trimEnd()
  companion = spawn(process.execPath, ['main.js', `--config-dir=${config}`, '--machine-id=pixera-cue-integration',
    `--admin-address=${host}`, `--admin-port=${companionPort}`, '--no-notifications'], { cwd: resources })
  for (const stream of [companion.stdout, companion.stderr]) {
    stream.on('data', chunk => { log = (log + chunk.toString()).slice(-12000) })
  }

  async function getPage(number) {
    const response = await fetch(`${origin}/int/export/page/${number}?format=json`, { signal: AbortSignal.timeout(3000) })
    assert.equal(response.status, 200)
    return response.json()
  }
  const startPage = await until(() => getPage(1).catch(() => null), 'Companion ist nicht gestartet.')
  assert.match(startPage.companionBuild, /^5\.1\./)

  websocket = new WebSocket(`ws://${host}:${companionPort}/trpc`)
  await once(websocket, 'open', { signal: AbortSignal.timeout(5000) })
  let pendingReply
  websocket.onmessage = ({ data }) => {
    if (data === 'PING') return websocket.send('PONG')
    const message = JSON.parse(data)
    if (message.id === pendingReply?.id) pendingReply.resolve(message)
  }
  let requestID = 0
  async function rpc(path, input) {
    const id = ++requestID
    const message = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`Companion-Timeout: ${path}`)), 10_000)
      pendingReply = { id, resolve: result => { clearTimeout(timer); resolve(result) } }
      websocket.send(JSON.stringify({ id, method: 'mutation', params: { path: 'importExport.' + path, input } }))
    })
    assert.equal(message.error, undefined, JSON.stringify(message.error))
    return message.result.data
  }

  const filenames = (await readdir(pages)).sort()
  assert.equal(filenames.length, 2)
  const locations = []
  let connectionID
  for (const [index, name] of filenames.entries()) {
    const data = await readFile(join(pages, name))
    const sessionId = await rpc('prepareImport.start', { name, size: data.length })
    await rpc('prepareImport.uploadChunk', { sessionId, offset: 0, data: data.toString('base64') })
    const [error, preview] = await rpc('prepareImport.complete', {
      sessionId, expectedChecksum: createHash('sha1').update(data).digest('hex'), userData: null,
    })
    assert.equal(error, null)
    assert.equal(preview.page.name, `PIXERA Cues ${index + 1}/2`)
    await rpc('importSinglePage', {
      targetPage: -1, sourcePage: preview.oldPageNumber,
      connectionIdRemapping: connectionID ? { 'pixera-cue-buttons': connectionID } : {},
    })
    const pageNumber = index + 2
    const imported = await getPage(pageNumber)
    const [importedID] = Object.keys(imported.instances)
    assert.ok(importedID)
    connectionID ??= importedID
    assert.equal(importedID, connectionID)
    assert.equal(imported.instances[importedID].moduleId, 'avstumpfl-pixera')
    for (const [row, controls] of Object.entries(imported.page.controls)) {
      for (const [column, control] of Object.entries(controls)) {
        if (control.type === 'button-layered') locations.push(`${pageNumber}/${row}/${column}`)
      }
    }
  }

  assert.equal(locations.length, 13)
  await until(() => moduleConnected, 'Das PIXERA-Modul verbindet sich nicht mit dem Testserver.', 45_000)
  assert.equal(cueCommands.length, 0)
  for (const [index, location] of locations.entries()) {
    const response = await fetch(`${origin}/api/location/${location}/press`, { method: 'POST' })
    assert.equal(await response.text(), 'ok')
    await until(() => cueCommands.length > index, `Kein Cue-Befehl für Button ${location}.`)
  }
  assert.deepEqual(cueCommands.map(({ method, params }) => [method, params.handle]),
    Array.from({ length: 13 }, (_, index) => ['Pixera.Timelines.Cue.apply', 6_015_490_707_415_749 + index]))
  console.log('Companion: 2 Seiten importiert, 13 Buttons ausgelöst und alle PIXERA-Befehle empfangen.')
} catch (error) {
  console.error(log)
  throw error
} finally {
  websocket?.close()
  if (companion && companion.exitCode === null && companion.signalCode === null) {
    const stopped = once(companion, 'exit')
    companion.kill('SIGTERM')
    await stopped
  }
  for (const socket of sockets) socket.destroy()
  pixera.close()
}
