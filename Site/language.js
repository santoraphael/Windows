// Keep the live demo, focus and expanded answers intact while switching languages.
const choices = [...document.querySelectorAll('.languages a')]
const translations = [...document.querySelectorAll('[data-en], [data-en-label]')].map(element => {
  const attribute = element.hasAttribute('data-en-label') ? 'aria-label'
    : element.matches('meta') ? 'content' : null
  const pt = attribute ? element.getAttribute(attribute) : element.textContent
  const en = element.dataset.enLabel ?? element.dataset.en
  return lang => {
    const text = lang === 'en' ? en : pt
    if (attribute) element.setAttribute(attribute, text)
    else element.textContent = text
  }
})

function showLanguage(lang) {
  document.documentElement.lang = lang
  for (const translate of translations) translate(lang)
  for (const link of choices) {
    if (link.hreflang === lang) link.setAttribute('aria-current', 'true')
    else link.removeAttribute('aria-current')
  }
}

const preference = 'windows.language'
function initialLanguage() {
  const query = new URL(location.href).searchParams.get('lang')
  if (choices.some(link => link.hreflang === query)) return query
  try {
    const saved = localStorage.getItem(preference)
    if (choices.some(link => link.hreflang === saved)) return saved
  } catch { /* Storage may be unavailable in private browsing. */ }
  const preferred = navigator.languages.find(lang => /^(pt|en)(-|$)/i.test(lang))
  return /^en/i.test(preferred) ? 'en' : 'pt-BR'
}

for (const link of choices) {
  link.addEventListener('click', event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
    event.preventDefault()
    const lang = link.hreflang
    showLanguage(lang)
    try { localStorage.setItem(preference, lang) } catch { /* The URL still works. */ }
    const url = new URL(location.href)
    url.searchParams.set('lang', lang)
    if (location.protocol !== 'file:') history.replaceState(history.state, '', url)
  })
}
showLanguage(initialLanguage())
