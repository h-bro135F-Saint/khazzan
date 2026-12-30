const INK = '#0B3240'

/** The ground line sits 170 units above the bottom; .hero in site.css lines the soil up with it. */
export function House({ label }: { label: string }) {
  return (
    <svg className="house" viewBox="0 0 720 640" role="img" aria-label={label} fill="none" stroke={INK} strokeWidth="6" strokeLinejoin="round" strokeLinecap="round">
      <path d="M84 470q10-90-2-178" strokeWidth="16" stroke="#8A6A3F" strokeLinecap="butt" />
      <g fill="#2F7D5B" stroke="none">
        <path d="M82 296q-66-30-84 44 38-48 84-44zM82 296q66-34 92 36-42-42-92-36zM82 296q-54-74-98-22 54-18 98 22zM82 296q44-82 98-34-58-8-98 34zM82 296q-18-68 14-86 16 48-14 86z" />
      </g>
      <path d="M170 210h400v260H170z" fill="#fff" />
      <path d="M156 190h428v24H156z" fill="#fff" />
      <path d="M170 340h400" />
      <path d="M204 248h74v58h-74zM241 248v58" fill="#DCEFF7" />
      <path d="M214 470v-92h62v92" fill={INK} />
      <path d="M382 214v126M382 340v130" />
      {/* Kitchen: the pipe comes down from the roof tank to the tap. */}
      <path d="M420 414h130M432 414v56M538 414v56" />
      <path d="M452 190v-22" stroke="#0B6E9B" strokeWidth="9" />
      <path d="M452 190v186h34v12" stroke="#0B6E9B" strokeWidth="9" />
      <path d="M486 396v12" stroke="#5EB3D3" strokeWidth="6" />
      <path d="M466 414q2 22 20 22t20-22" fill="#DCEFF7" />
      {/* Roof tank, cut open. */}
      <path d="M392 178h152M410 178v12M526 178v12" />
      <path d="M402 70q66-30 132 0v108H402z" fill="#fff" stroke="none" />
      <g className="fill"><path d="M402 96q22-10 44 0t44 0 44 0v82H402z" fill="#0B6E9B" stroke="none" /></g>
      <path d="M402 70q66-30 132 0v108H402z" /><path d="M446 40h44v14h-44z" fill={INK} />
      {/* Ground tank and the pipe up to the roof. */}
      <path d="M286 512h300v106H286z" fill="#fff" stroke="none" />
      <g className="fill"><path d="M286 536q25-10 50 0t50 0 50 0 50 0 50 0 50 0v82H286z" fill="#0B6E9B" stroke="none" /></g>
      <path d="M286 512h300v106H286z" />
      <path d="M326 470v42M386 470v42" /><path d="M314 458h84v12h-84z" fill={INK} />
      <path d="M556 596V492h60V84h-82" stroke="#0B6E9B" strokeWidth="9" />
      <path d="M596 430h40v40h-40z" fill="#F26B21" />
      <path d="M-1400 470H314M398 470h1700" />
    </svg>
  )
}

/** The same tank through the six steps of a visit. site.css moves the parts from data-step. */
export function OpenTank({ step }: { step: number }) {
  return (
    <svg className="open-tank" data-step={step} viewBox="0 0 520 440" aria-hidden="true" fill="none" strokeLinecap="round" strokeLinejoin="round">
      <path d="M60 90h400v310H60z" fill="#fff" />
      <g className="stains" stroke="#C9BC94" strokeWidth="10"><path d="M66 168h34M66 196h20M454 180h-40M454 210h-22M66 300h24M454 320h-30" /></g>
      <g className="old-water"><path d="M60 160q33-12 67 0t66 0 67 0 67 0 66 0 67 0v240H60z" fill="#8FA88B" /></g>
      <g className="new-water"><path d="M60 140q33-12 67 0t66 0 67 0 67 0 66 0 67 0v260H60z" fill="#5EB3D3" /></g>
      <path className="dirt" d="M60 400v-26q40-22 90-10t100-4 110 6 100-12v46z" fill="#A98F5B" />
      <g className="hose"><path d="M260 20v346" stroke="#F26B21" strokeWidth="14" /><path d="M240 372h40" stroke="#F26B21" strokeWidth="22" /></g>
      <g className="brush"><path d="M262 30l116 212" stroke="#8A6A3F" strokeWidth="12" /><path d="M350 262l62-34" stroke="#0B3240" strokeWidth="26" /><path d="M362 284l60-33" stroke="#F26B21" strokeWidth="16" strokeDasharray="1 17" /></g>
      <g className="spray"><path d="M260 30v110" stroke="#0B3240" strokeWidth="12" /><path d="M240 146h40" stroke="#0B3240" strokeWidth="22" />
        <g stroke="#0B6E9B" strokeWidth="9" strokeDasharray="1 26"><path d="M232 172L100 320M248 178l-62 190M260 180v200M272 178l62 190M288 172l132 148" /></g></g>
      <path d="M60 90h400v310H60z" stroke="#0B3240" strokeWidth="10" />
      <path d="M210 90V62M310 90V62" stroke="#0B3240" strokeWidth="10" />
      <path className="lid" d="M196 48h128" stroke="#0B3240" strokeWidth="22" />
      <g className="frame" stroke="#F26B21" strokeWidth="9"><path d="M92 156v-34h34M428 156v-34h-34M92 334v34h34M428 334v34h-34" /></g>
      <g className="card-mark"><path d="M176 150h168v196H176z" fill="#fff" stroke="#0B3240" strokeWidth="9" /><circle cx="260" cy="174" r="7" fill="#0B3240" />
        <path d="M200 216l10 10 18-20M200 262l10 10 18-20M200 308l10 10 18-20" stroke="#0B6E9B" strokeWidth="8" /><path d="M248 218h72M248 264h72M248 310h46" stroke="#0B3240" strokeWidth="8" /></g>
    </svg>
  )
}
