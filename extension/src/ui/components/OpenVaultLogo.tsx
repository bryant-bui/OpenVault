interface OpenVaultLogoProps { variant?: "crest"|"dial"|"light"; size?: number; rotated?: boolean; className?: string; }
/** OpenVault 1A: royal-blue rounded square, white split O, center dot. */
export function OpenVaultLogo({variant="crest",size=40,rotated=false,className=""}:OpenVaultLogoProps){
  return <svg width={size} height={size} viewBox="0 0 100 100" fill="none" className={className} aria-hidden="true">
    {variant!=="light" ? <rect x="2" y="2" width="96" height="96" rx="24" fill="#003BC3"/> : null}
    <g style={{transformOrigin:"50px 50px",transform:rotated?"rotate(90deg)":"rotate(0deg)",transition:"transform 270ms cubic-bezier(0.22,1,0.36,1)"}}>
      <path d="M43 20.5A32 32 0 1 0 43 79.5" stroke="#fff" strokeWidth="15" strokeLinecap="butt"/>
      <path d="M57 20.5A32 32 0 1 1 57 79.5" stroke="#fff" strokeWidth="15" strokeLinecap="butt"/>
      <circle cx="50" cy="50" r="4" fill="#fff"/>
    </g>
  </svg>;
}

/** Vault+ KÉT-3: 1A split arcs + safe-dial ticks near inner edge + center dot. */
export function VaultPlusLogo({size=40,className=""}:{size?:number;className?:string}){
 const ticks=Array.from({length:8},(_,i)=>i*45);
 return <svg width={size} height={size} viewBox="0 0 100 100" fill="none" className={className} aria-hidden="true">
  <rect x="2" y="2" width="96" height="96" rx="24" fill="#003BC3"/>
  <path d="M43 20.5A32 32 0 1 0 43 79.5" stroke="#fff" strokeWidth="15"/>
  <path d="M57 20.5A32 32 0 1 1 57 79.5" stroke="#fff" strokeWidth="15"/>
  {ticks.map(a=><line key={a} x1="50" y1="38" x2="50" y2="43" stroke="#fff" strokeWidth="3" strokeLinecap="round" transform={`rotate(${a} 50 50)`}/>)}
  <circle cx="50" cy="50" r="4" fill="#fff"/>
 </svg>;
}
