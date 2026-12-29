// Both languages are in the page: Turkish as text, English in `data-en`.
const nodes = [...document.querySelectorAll('[data-en]')], button = document.getElementById('language');
for (const node of nodes) node.dataset.tr = node.textContent;

export function speak(language) {
  document.documentElement.lang = language;
  for (const node of nodes) node.textContent = node.dataset[language];
  button.textContent = language === 'tr' ? 'English' : 'Türkçe';
  button.lang = language === 'tr' ? 'en' : 'tr';
  dispatchEvent(new Event('language'));
}
button.addEventListener('click', () => speak(document.documentElement.lang === 'tr' ? 'en' : 'tr'));
speak(/^\/(delete-account|child-safety)/.test(location.pathname) || !navigator.language.startsWith('tr') ? 'en' : 'tr');
