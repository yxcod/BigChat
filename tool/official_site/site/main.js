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
  qr.src = 'qr.png'
  content.append(qr, element('p', '用手机相机扫码，打开全信官网'), element('p', 'quanxinapp.com'))
}

// Check availability only on demand. Never prefetch the APK.
download.onclick = async event => {
  event.preventDefault()
  if (download.hasAttribute('aria-busy')) return
  if (location.protocol === 'file:') {
    notice.textContent = '请在 quanxinapp.com 下载客户端。'
    return
  }
  download.setAttribute('aria-busy', 'true')
  notice.textContent = '正在检查下载链接…'
  const check = new AbortController()
  const timeout = setTimeout(() => check.abort(), 8000)
  try {
    const response = await fetch(download.href, {
      method: 'HEAD', cache: 'no-store', signal: check.signal, redirect: 'error'
    })
    if (response.status === 404) {
      notice.textContent = 'Android 版暂未开放下载，请稍后再来。'
      return
    }
    if (!response.ok || !response.headers.get('content-type')?.startsWith('application/vnd.android.package-archive')) {
      throw new Error('Unavailable')
    }
    notice.textContent = '已请求下载，适用于 ARM64 安卓设备。'
    location.assign(download.href)
  } catch {
    notice.textContent = '暂时无法连接下载服务，请稍后重试。'
  } finally {
    clearTimeout(timeout)
    download.removeAttribute('aria-busy')
  }
}

document.querySelector('#history').onclick = async () => {
  show('Android 版本记录')
  if (location.protocol === 'file:') {
    content.textContent = '请在 quanxinapp.com 查看版本记录。'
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
