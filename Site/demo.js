const group = document.querySelector('#group')
const grips = [...document.querySelectorAll('.grip')]
for (const grip of grips) {
  const x = grip.classList.contains('x')
  const value = () => Number(grip.getAttribute('aria-valuenow'))
  const initial = value()
  function set(percent) {
    const next = Math.max(30, Math.min(70, Math.round(percent)))
    group.style.setProperty(x ? '--x' : '--y', next + '%')
    grip.setAttribute('aria-valuenow', next)
  }
  function position(event) {
    const rect = grip.parentElement.getBoundingClientRect()
    return 100 * (x ? (event.clientX - rect.left) / rect.width : (event.clientY - rect.top) / rect.height)
  }
  let offset
  grip.onpointerdown = event => {
    if (!event.isPrimary || event.button !== 0) return
    grip.setPointerCapture(event.pointerId)
    offset = position(event) - value()
  }
  grip.onpointermove = event => {
    if (grip.hasPointerCapture(event.pointerId)) set(position(event) - offset)
  }
  grip.onkeydown = event => {
    const delta = x ? {ArrowLeft:-2, ArrowRight:2} : {ArrowUp:-2, ArrowDown:2}
    if (event.key in delta) set(value() + delta[event.key])
    else if (event.key === 'Home') set(30)
    else if (event.key === 'End') set(70)
    else return
    event.preventDefault()
  }
  grip.ondblclick = () => set(initial)
  document.getElementById('reset').addEventListener('click', () => set(initial))
}

// The film and the simulator share one square stage. Only the active
// layer is interactive, even while the two layers are fading.
const hero = document.querySelector('.hero')
const demo = document.getElementById('demo')
const movie = document.getElementById('film')
const switchDemo = document.getElementById('switch-demo')
const play = document.getElementById('play')
const seek = demo.querySelector('input[type=range]')
const clock = demo.querySelector('.elapsed')
const save = document.getElementById('save-film')
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)')
const showingFilm = () => hero.classList.contains('show-film')

const films = [...demo.querySelectorAll('[data-film]')]
let selectedFilm = location.hash === '#monitores' ? 'Arrange' : 'Windows'

function selectFilm(name, autoplay = true) {
  selectedFilm = name
  for (const button of films) button.setAttribute('aria-pressed', button.dataset.film === name)
  showMovie(autoplay)
}

for (const button of films) button.addEventListener('click', () => {
  history.replaceState(history.state, '', button.dataset.film === 'Arrange' ? '#monitores' : '#video')
  selectFilm(button.dataset.film)
})

function showSimulator() {
  const focused = demo.contains(document.activeElement)
  hero.classList.remove('show-film')
  movie.autoplay = false
  movie.pause()
  movie.inert = true
  group.inert = false
  if (focused) grips[0].focus({ preventScroll: true })
  for (const button of films) button.setAttribute('aria-pressed', 'false')
  if (['#video', '#monitores'].includes(location.hash)) {
    history.replaceState(history.state, '', location.pathname + location.search)
  }
}

function startPlayback() {
  // A browser may require a user gesture, especially in low power mode.
  movie.play().catch(() => {
    if (movie.paused) hero.classList.remove('playing')
  })
}

function showMovie(autoplay = true, position = 0) {
  group.inert = true
  movie.inert = false
  hero.classList.add('show-film')
  save.href = selectedFilm + '-' + document.documentElement.lang + '.mp4'
  if (movie.src !== save.href) movie.src = save.href
  movie.currentTime = position
  movie.muted = true
  movie.autoplay = autoplay
  if (autoplay) startPlayback()
}

function togglePlayback() {
  if (movie.paused) startPlayback()
  else movie.pause()
}

movie.addEventListener('click', togglePlayback)
play.addEventListener('click', togglePlayback)
movie.addEventListener('play', () => hero.classList.add('playing'))
movie.addEventListener('pause', () => hero.classList.remove('playing'))
movie.addEventListener('ended', showSimulator)
movie.addEventListener('error', () => {
  showSimulator()
  switchDemo.hidden = true
})
movie.addEventListener('loadedmetadata', () => { seek.max = movie.duration })
movie.addEventListener('timeupdate', () => {
  const time = Math.floor(movie.currentTime)
  clock.textContent = Math.floor(time / 60) + ':' + String(time % 60).padStart(2, '0')
  seek.value = movie.currentTime
  seek.style.setProperty('--time', (100 * movie.currentTime / Number(seek.max)) + '%')
})
seek.addEventListener('input', () => { movie.currentTime = Number(seek.value) })

switchDemo.addEventListener('click', () => {
  if (showingFilm()) showSimulator()
  else selectFilm(selectedFilm)
  demo.scrollIntoView({ block: 'nearest' })
})
new MutationObserver(() => {
  if (showingFilm()) showMovie(!movie.paused, movie.currentTime)
}).observe(document.documentElement, { attributes: true, attributeFilter: ['lang'] })

function openDemo() {
  if (location.hash === '#demo') showSimulator()
  else if (location.hash === '#monitores' || location.hash === '#video') {
    selectFilm(location.hash === '#monitores' ? 'Arrange' : 'Windows')
    demo.scrollIntoView({ block: 'nearest' })
  }
}
window.addEventListener('hashchange', openDemo)
if (['#demo', '#monitores', '#video'].includes(location.hash)) openDemo()
else selectFilm(selectedFilm, !reducedMotion.matches)
