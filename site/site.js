// Menu on mobile and capture swap in gallery. Without this, thumbnails continue opening the image.
const abrir = document.querySelector('.abrir');
abrir.addEventListener('click', () => {
  const aberto = abrir.closest('.menu').classList.toggle('aberto');
  abrir.setAttribute('aria-expanded', aberto);
});
document.querySelectorAll('.galeria').forEach(galeria => {
  const imagem = galeria.querySelector('figure img');
  const legenda = galeria.querySelector('figcaption');
  const links = galeria.querySelectorAll('.miniaturas a');
  links.forEach(link => link.addEventListener('click', evento => {
    evento.preventDefault();
    imagem.src = link.getAttribute('href');
    imagem.alt = link.dataset.titulo + ': ' + link.dataset.legenda;
    galeria.querySelector('figure a').href = link.getAttribute('href');
    legenda.querySelector('strong').textContent = link.dataset.titulo + '.';
    legenda.querySelector('span').textContent = link.dataset.legenda;
    links.forEach(outro => outro.removeAttribute('aria-current'));
    link.setAttribute('aria-current', 'true');
  }));
});
// Page index in menu: closes menu on mobile and marks the section currently on screen.
const indice = [...document.querySelectorAll('.sub a')];
indice.forEach(link => link.addEventListener('click', () => {
  abrir.closest('.menu').classList.remove('aberto');
  abrir.setAttribute('aria-expanded', 'false');
}));
if (indice.length) {
  const secoes = indice.map(link => document.querySelector(link.getAttribute('href')));
  const marcar = () => {
    let atual = -1;
    secoes.forEach((secao, i) => { if (secao.getBoundingClientRect().top < Math.min(innerHeight * 0.35, 160)) atual = i; });
    if (innerHeight + scrollY >= document.documentElement.scrollHeight - 4) atual = secoes.length - 1;
    indice.forEach((link, i) => link.classList.toggle('ativo', i === atual));
  };
  addEventListener('scroll', marcar, { passive: true });
  marcar();
}

// "All Done" page: filters list while typing, ignoring accents and case.
const filtro = document.querySelector('.filtro');
if (filtro) {
  const simples = texto => texto.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  // singular and plural find the same thing: cloud and clouds, auction and auctions, house and houses
  const raiz = palavra => palavra.length < 5 ? palavra : palavra.replace(/(oes|aes|ao|ns|m|is|l|es|s)$/, '');
  const campo = filtro.querySelector('input');
  const resultado = filtro.querySelector('output');
  const inicial = resultado.textContent;
  const blocos = [...document.querySelectorAll('.pronto')].map(bloco => ({
    bloco, nome: simples(bloco.querySelector('h3').textContent),
    linhas: [...bloco.querySelectorAll('li')].map(li => ({ li, texto: simples(li.textContent), extra: li.classList.contains('extra') })),
  }));
  const filtrar = () => {
    const palavras = simples(campo.value).split(/\s+/).filter(Boolean).map(raiz);
    const achou = texto => palavras.every(palavra => texto.includes(palavra));
    let total = 0;
    blocos.forEach(({ bloco, nome, linhas }) => {
      let visiveis = 0;
      linhas.forEach(({ li, texto, extra }) => {
        const mostra = palavras.length ? achou(texto) || (!extra && achou(nome)) : !extra;
        li.hidden = !mostra;
        visiveis += mostra;
      });
      bloco.hidden = !visiveis;
      total += visiveis;
    });
    document.querySelectorAll('.prontos .grupo').forEach(grupo => { grupo.hidden = !grupo.querySelector('.pronto:not([hidden])'); });
    document.querySelector('.vazio').hidden = total > 0;
    resultado.textContent = !palavras.length ? inicial : total === 1 ? '1 result' : total + ' results';
  };
  campo.value = new URLSearchParams(location.search).get('q') || '';
  campo.addEventListener('input', filtrar);
  filtro.addEventListener('submit', evento => evento.preventDefault());
  filtrar();
}
