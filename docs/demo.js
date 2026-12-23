const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches;
const toast=document.querySelector('.toast');let toastTimer;
function showToast(message){toast.textContent=message;toast.classList.add('show');clearTimeout(toastTimer);toastTimer=setTimeout(()=>toast.classList.remove('show'),2600)}
function showScreen(id){
 document.querySelectorAll('[data-panel]').forEach(panel=>panel.classList.toggle('active',panel.dataset.panel===id));
 document.querySelectorAll('[data-screen]').forEach(button=>button.classList.toggle('active',button.dataset.screen===id));
 const phone=document.querySelector('#androidDemo');
 if(id.startsWith('a-')) phone.dataset.active=['a-home','a-vault','a-items'].includes(id)?id:'a-home';
 document.querySelectorAll('.liquid-slot').forEach(slot=>slot.classList.toggle('active',slot.dataset.go===phone.dataset.active));
}
document.querySelectorAll('[data-screen]').forEach(button=>button.addEventListener('click',()=>showScreen(button.dataset.screen)));
document.querySelectorAll('[data-go]').forEach(el=>{
 el.addEventListener('click',()=>showScreen(el.dataset.go));
 el.addEventListener('keydown',event=>{if(event.key==='Enter'||event.key===' '){event.preventDefault();showScreen(el.dataset.go)}});
});
document.querySelectorAll('[data-platform]').forEach(tab=>tab.addEventListener('click',()=>{
 document.querySelectorAll('[data-platform]').forEach(item=>item.setAttribute('aria-selected',String(item===tab)));
 const android=tab.dataset.platform==='android';
 document.querySelector('#androidDemo').classList.toggle('hidden',!android);
 document.querySelector('#extensionDemo').classList.toggle('hidden',android);
 document.querySelectorAll('[data-menu]').forEach(menu=>menu.classList.toggle('hidden',(menu.dataset.menu==='android')!==android));
 showScreen(android?'a-home':'e-vault');
}));
document.querySelectorAll('[data-toast]').forEach(el=>el.addEventListener('click',()=>showToast(el.dataset.toast)));
async function copyText(value){try{await navigator.clipboard.writeText(value);showToast('Đã sao chép dữ liệu demo')}catch{showToast('Demo: nội dung sẵn sàng để sao chép')}}
document.querySelectorAll('[data-copy]').forEach(el=>el.addEventListener('click',()=>copyText(el.dataset.copy)));
document.querySelectorAll('[data-copy-target]').forEach(el=>el.addEventListener('click',()=>copyText(document.getElementById(el.dataset.copyTarget)?.textContent.trim()||'demo-password')));
const themeToggle=document.querySelector('#themeToggle');
function setTheme(dark){document.body.classList.toggle('dark',dark);themeToggle.textContent=dark?'Light':'Dark';themeToggle.setAttribute('aria-pressed',String(dark))}
themeToggle.addEventListener('click',()=>setTheme(!document.body.classList.contains('dark')));
document.querySelectorAll('[data-theme="dark"]').forEach(el=>el.addEventListener('click',()=>setTheme(true)));
const password=document.querySelector('#demoPassword');const togglePassword=document.querySelector('#togglePassword');
togglePassword?.addEventListener('click',()=>{const shown=password.textContent.includes('demo');password.textContent=shown?'••••••••••••':'demo-password';togglePassword.setAttribute('aria-label',shown?'Hiện mật khẩu':'Ẩn mật khẩu')});
document.querySelector('#rescan')?.addEventListener('click',event=>{
 const button=event.currentTarget;button.disabled=true;button.textContent='Đang quét…';
 setTimeout(()=>{button.disabled=false;button.textContent='↻ Quét lại';document.querySelector('#hibpState').textContent='0 →';showToast('Demo: quét xong, không phát hiện lộ lọt')},reduced?50:900);
});
const generated=document.querySelector('#generated');const length=document.querySelector('#length');const lengthValue=document.querySelector('#lengthValue');
function generate(){
 const chars='ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!@#$%';const bytes=new Uint32Array(Number(length.value));crypto.getRandomValues(bytes);
 generated.textContent=[...bytes].map(value=>chars[value%chars.length]).join('');lengthValue.textContent=`${length.value} ký tự`;
}
length?.addEventListener('input',generate);document.querySelector('#regen')?.addEventListener('click',generate);generate();
document.querySelectorAll('.chip').forEach(chip=>chip.addEventListener('click',()=>{
 chip.parentElement.querySelectorAll('.chip').forEach(item=>item.classList.remove('selected'));chip.classList.add('selected');
}));
const initial=location.hash.slice(1);
if(initial.startsWith('e-')){document.querySelector('[data-platform=extension]').click();showScreen(initial)}else showScreen(initial.startsWith('a-')?initial:'a-home');
