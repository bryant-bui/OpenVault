const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;

// Scroll reveal
const reveal = document.querySelectorAll('.reveal');
if (reduced || !('IntersectionObserver' in window)) {
  reveal.forEach(el => el.classList.add('visible'));
} else {
  const io = new IntersectionObserver(entries => {
    entries.forEach(entry => {
      if (entry.isIntersecting) {
        entry.target.classList.add('visible');
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.14, rootMargin: '0px 0px -6% 0px' });
  reveal.forEach(el => io.observe(el));
}

// Accessible Light/Dark comparison sliders. The native range input provides
// touch, mouse and keyboard control; CSS clips the Light image to --split.
document.querySelectorAll('.compare').forEach(compare => {
  const input = compare.querySelector('input[type="range"]');
  const setSplit = value => compare.style.setProperty('--split', `${value}%`);
  setSplit(input.value);
  input.addEventListener('input', () => setSplit(input.value));

  if (!reduced) {
    let animated = false;
    const io = new IntersectionObserver(entries => {
      if (!entries[0].isIntersecting || animated) return;
      animated = true;
      io.disconnect();
      const start = performance.now();
      const tick = now => {
        const t = Math.min((now - start) / 1300, 1);
        const eased = 1 - Math.pow(1 - t, 3);
        const value = 50 + Math.sin(eased * Math.PI * 2) * 18 * (1 - eased);
        input.value = value;
        setSplit(value);
        if (t < 1) requestAnimationFrame(tick);
        else { input.value = 50; setSplit(50); }
      };
      requestAnimationFrame(tick);
    }, { threshold: 0.45 });
    io.observe(compare);
  }
});

// Hero tilt/parallax, pointer devices only.
const stage = document.querySelector('[data-tilt]');
if (stage && !reduced && matchMedia('(pointer:fine)').matches) {
  let frame = 0;
  stage.addEventListener('pointermove', event => {
    const rect = stage.getBoundingClientRect();
    const x = (event.clientX - rect.left) / rect.width - 0.5;
    const y = (event.clientY - rect.top) / rect.height - 0.5;
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => {
      stage.querySelector('.phone').style.transform = `rotate(-3deg) translate3d(${x * -14}px,${y * -10}px,34px) rotateY(${x * 5}deg) rotateX(${y * -4}deg)`;
      stage.querySelector('.browser').style.transform = `rotate(1.5deg) translate3d(${x * 12}px,${y * 9}px,0) rotateY(${x * 3}deg) rotateX(${y * -2.5}deg)`;
    });
  });
  stage.addEventListener('pointerleave', () => {
    stage.querySelector('.phone').style.transform = '';
    stage.querySelector('.browser').style.transform = '';
  });
}

// Interactive feature explorer.
const features = {
  autofill: {
    title: 'Sign in without exposing the vault',
    text: 'Android Autofill, Credential Manager passkeys and Chrome autofill keep unlock inside the trusted app or extension popup—never in a web page.',
    list: ['Fingerprint on Android', 'PIN or master password in Chrome', 'Domain-aware matching']
  },
  vaultplus: {
    title: 'A separate safe for the documents that matter',
    text: 'Vault+ encrypts identity documents, PDFs and photos before upload, with folders, favourites, trash and a recovery key.',
    list: ['10 GB total quota', '5 MB per file', 'Master password + fingerprint on Android']
  },
  watchtower: {
    title: 'Know which passwords need attention',
    text: 'Watchtower scores weak, reused and exposed passwords and highlights accounts missing 2FA or passkeys.',
    list: ['HIBP k-anonymity checks', 'On-device matching', 'No automatic scan on unlock']
  },
  generator: {
    title: 'Strong secrets, ready when you are',
    text: 'Generate passwords, passphrases and PINs with secure randomness, then keep TOTP codes beside the login they protect.',
    list: ['Secure browser/device randomness', 'EFF passphrase mode', 'QR-scanned 2FA codes']
  }
};
const tabs = [...document.querySelectorAll('[data-feature]')];
const title = document.querySelector('#feature-title');
const text = document.querySelector('#feature-text');
const list = document.querySelector('#feature-list');
const index = document.querySelector('.feature-index');
tabs.forEach((tab, i) => {
  tab.addEventListener('click', () => {
    tabs.forEach(item => item.setAttribute('aria-selected', String(item === tab)));
    const feature = features[tab.dataset.feature];
    const panel = document.querySelector('.feature-panel');
    panel.animate(reduced ? [] : [
      { opacity: 0.55, transform: 'translateY(10px)' },
      { opacity: 1, transform: 'translateY(0)' }
    ], { duration: 360, easing: 'cubic-bezier(.2,.7,.2,1)' });
    title.textContent = feature.title;
    text.textContent = feature.text;
    list.innerHTML = feature.list.map(item => `<li>${item}</li>`).join('');
    index.textContent = `${String(i + 1).padStart(2, '0')} / 04`;
  });
});
