const modal = document.querySelector('dialog')
const content = document.querySelector('#content')
const download = document.querySelector('#android')
const notice = document.querySelector('#notice')
let pending

function element(tag, text) {
  const item = document.createElement(tag)
  item.textContent = text
  return item
}

function show(title) {
  document.querySelector('#dialog-title').textContent = title
  content.replaceChildren()
  modal.showModal()
  modal.scrollTop = 0
}

document.querySelector('.close').onclick = () => modal.close()
modal.addEventListener('close', () => pending?.abort())
modal.onclick = event => {
  if (event.target !== modal) return
  const rect = modal.getBoundingClientRect()
  if (event.clientX < rect.left || event.clientX > rect.right ||
      event.clientY < rect.top || event.clientY > rect.bottom) modal.close()
}

document.querySelector('#scan').onclick = () => {
  show('扫码下载')
  const qr = new Image()
  qr.alt = '全信官网二维码'
  qr.src = 'qr.png?v=dual1'
  content.append(qr, element('p', '用手机相机扫码，打开全信官网'), element('p', 'www.quanxinapp.com'))
}

// A fresh small image checks TLS and reachability without requesting any APK.
const alternate = document.querySelector('#alternate')
const parallel = document.querySelector('#parallel')
const probe = new Image()
let chosen = false
let running
const deadline = setTimeout(() => { probe.onload = null }, 2500)
probe.onload = () => {
  clearTimeout(deadline)
  if (chosen || probe.naturalWidth !== 192 || probe.naturalHeight !== 192) return
  download.href = alternate.href
  download.querySelector('span').textContent = 'Android 直连下载'
  alternate.href = '/download'
  alternate.textContent = '通用下载（支持 IPv4）'
}
probe.src = 'https://quanxinapp.com:38471/icon.png?probe=' + Date.now()
for (const link of [download, alternate]) {
  link.addEventListener('click', () => {
    chosen = true
    running?.abort()
    notice.textContent = '已请求下载，适用于 ARM64 安卓设备。'
  })
}

// Optional same-origin fallback for networks with slow single streams.
async function assembleApk(signal) {
  const response = await fetch('/version', { cache: 'no-store', signal })
  if (!response.ok) throw Error()
  const [release] = await response.json()
  const { versionCode, fileSize, sha256, packageName, abi } = release
  if (packageName !== 'com.yxcod.bigchat' || abi !== 'arm64-v8a' ||
      !Number.isSafeInteger(versionCode) || versionCode < 1 ||
      !Number.isSafeInteger(fileSize) || fileSize < 1 || fileSize > 256 * 1024 * 1024 ||
      !/^[a-f0-9]{64}$/.test(sha256)) throw Error()
  const bytes = new Uint8Array(fileSize)
  const step = 1024 * 1024
  let next = 0, done = 0
  async function worker() {
    while (next < fileSize) {
      signal.throwIfAborted()
      const start = next
      next += step
      const end = Math.min(next, fileSize) - 1
      for (let attempt = 0; ; attempt++) {
        try {
          const part = await fetch('/android/' + versionCode + '.apk', {
            headers: { Range: 'bytes=' + start + '-' + end },
            signal: AbortSignal.any([signal, AbortSignal.timeout(45000)])
          })
          if (part.status !== 206 ||
              part.headers.get('content-range') !== 'bytes ' + start + '-' + end + '/' + fileSize) {
            await part.body?.cancel()
            throw Error()
          }
          const data = new Uint8Array(await part.arrayBuffer())
          if (data.length !== end - start + 1) throw Error()
          signal.throwIfAborted()
          bytes.set(data, start)
          done += data.length
          notice.textContent = '下载中 ' + Math.floor(100 * done / fileSize) + '% · 请保持页面打开'
          break
        } catch (err) {
          if (signal.aborted || attempt >= 1) throw err
        }
      }
    }
  }
  await Promise.all(Array.from({length: 4}, worker))
  notice.textContent = '正在校验安装包…'
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))
  signal.throwIfAborted()
  if (Array.from(digest, n => n.toString(16).padStart(2, '0')).join('') !== sha256) throw Error()
  return new Blob([bytes], {type: 'application/vnd.android.package-archive'})
}

if (window.crypto?.subtle && window.AbortSignal?.any && AbortSignal.timeout &&
    (!navigator.deviceMemory || navigator.deviceMemory >= 4)) parallel.hidden = false
parallel.onclick = async () => {
  if (running) {
    running.abort()
    notice.textContent = '已取消下载'
    return
  }
  chosen = true
  running = new AbortController()
  parallel.textContent = '取消下载'
  notice.textContent = '正在获取版本…'
  try {
    const blob = await assembleApk(AbortSignal.any([running.signal, AbortSignal.timeout(1200000)]))
    running.signal.throwIfAborted()
    const save = element('a', '保存 BigChat.apk')
    save.href = URL.createObjectURL(blob)
    save.download = 'BigChat.apk'
    save.style.textDecoration = 'underline'
    notice.replaceChildren(save)
    setTimeout(() => {
      URL.revokeObjectURL(save.href)
      if (save.isConnected) notice.textContent = '保存链接已过期'
    }, 120000)
  } catch {
    if (!running.signal.aborted) notice.textContent = '下载或校验失败，请使用普通下载'
  } finally {
    running.abort()
    running = null
    parallel.textContent = '多线程下载'
  }
}

document.querySelector('#history').onclick = async () => {
  show('Android 版本记录')
  if (location.protocol === 'file:') {
    content.textContent = '请在 www.quanxinapp.com 查看版本记录。'
    return
  }
  content.textContent = '正在读取版本记录…'
  const request = new AbortController()
  pending = request
  const timeout = setTimeout(() => request.abort(), 8000)
  try {
    const response = await fetch('/version', { signal: request.signal })
    if (response.status === 404) {
      content.textContent = '暂无公开版本记录。'
      return
    }
    if (!response.ok) throw new Error('Unavailable')
    const versions = await response.json()
    if (pending !== request || request.signal.aborted) return
    if (!Array.isArray(versions)) throw new Error('Invalid version list')
    content.replaceChildren()
    for (const release of versions.slice(0, 100)) {
      if (release?.packageName !== 'com.yxcod.bigchat' || release.abi !== 'arm64-v8a' ||
          !Array.isArray(release.changes) || !release.versionName) continue
      const entry = document.createElement('article')
      const heading = element('h3', 'v' + release.versionName)
      heading.append(element('time', release.publishDate))
      const changes = document.createElement('ul')
      for (const change of release.changes) changes.append(element('li', change))
      entry.append(heading, changes)
      content.append(entry)
    }
    if (!content.childElementCount) content.textContent = '暂无公开版本记录。'
  } catch {
    if (pending === request) content.textContent = '暂时无法读取版本记录，请稍后重试。'
  } finally {
    clearTimeout(timeout)
    if (pending === request) pending = undefined
  }
}
