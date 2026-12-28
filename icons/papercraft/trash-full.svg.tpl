<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash (Full)</title>
  <desc>A full tapered waste-bin in the theme's main gradient: pale paper sheets peeking over the rim, propping the highlight lid at a jaunty tilt.</desc>
  <defs>
    <linearGradient id="binBodyFull" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Inner back rim shadow -->
    <rect x="136" y="164" width="240" height="28" rx="10" fill="{{ icon_shadow }}" opacity=".45"/>

    <!-- Overflowing pale paper sheets -->
    <g transform="rotate(-13 196 172)">
      <rect x="148" y="116" width="106" height="104" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
      <rect x="148" y="116" width="106" height="104" rx="12" fill="{{ icon_paper }}"/>
      <rect x="166" y="140" width="64" height="10" rx="5" fill="{{ icon_ink }}" opacity=".7"/>
      <rect x="166" y="160" width="48" height="10" rx="5" fill="{{ icon_ink }}" opacity=".45"/>
    </g>

    <g transform="rotate(11 296 168)">
      <rect x="244" y="114" width="106" height="100" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
      <rect x="244" y="114" width="106" height="100" rx="12" fill="{{ icon_paper }}"/>
      <rect x="262" y="138" width="64" height="10" rx="5" fill="{{ icon_ink }}" opacity=".65"/>
      <rect x="262" y="158" width="52" height="10" rx="5" fill="{{ icon_ink }}" opacity=".4"/>
    </g>

    <!-- Center folded sheet -->
    <g transform="rotate(-3 252 164)">
      <rect x="210" y="124" width="84" height="78" rx="12" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="210" y="124" width="84" height="78" rx="12" fill="{{ icon_paper }}"/>
      <rect x="228" y="148" width="48" height="10" rx="5" fill="{{ icon_mark }}"/>
    </g>

    <!-- Tapered bin body in bright theme main gradient -->
    <path d="M132 178H380L358 410Q356 430 336 430H176Q156 430 154 410Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M132 178H380L358 410Q356 430 336 430H176Q156 430 154 410Z" fill="url(#binBodyFull)"/>

    <!-- Sculpted vertical grooves -->
    <g fill="{{ icon_shadow }}" opacity=".32">
      <rect x="186" y="224" width="22" height="154" rx="11"/>
      <rect x="245" y="224" width="22" height="154" rx="11"/>
      <rect x="304" y="224" width="22" height="154" rx="11"/>
    </g>

    <!-- Jauntily tilted lid propped up by the papers -->
    <g transform="rotate(12 266 124)">
      <rect x="224" y="76" width="84" height="34" rx="13" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
      <rect x="224" y="76" width="84" height="34" rx="13" fill="{{ icon_paper }}"/>
      <rect x="244" y="89" width="44" height="9" rx="4.5" fill="{{ icon_ink }}" opacity=".55"/>

      <rect x="122" y="104" width="288" height="42" rx="15" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
      <rect x="122" y="104" width="288" height="42" rx="15" fill="{{ icon_mark }}"/>
    </g>
  </g>
</svg>
