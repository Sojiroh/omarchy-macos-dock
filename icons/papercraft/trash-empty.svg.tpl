<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash (Empty)</title>
  <desc>A sleek tapered waste-bin in the theme's main gradient with recessed slots, topped by a vivid highlight lid and pale handle, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="binBody" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- Tapered bin body in bright theme main gradient -->
    <path d="M132 168H380L358 408Q356 428 336 428H176Q156 428 154 408Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M132 168H380L358 408Q356 428 336 428H176Q156 428 154 408Z" fill="url(#binBody)"/>

    <!-- Sculpted vertical grooves (matching Folio's front detail) -->
    <g fill="{{ icon_shadow }}" opacity=".32">
      <rect x="186" y="216" width="22" height="158" rx="11"/>
      <rect x="245" y="216" width="22" height="158" rx="11"/>
      <rect x="304" y="216" width="22" height="158" rx="11"/>
    </g>

    <!-- Handle on top of the lid -->
    <rect x="214" y="92" width="84" height="36" rx="14" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="214" y="92" width="84" height="36" rx="14" fill="{{ icon_paper }}"/>
    <rect x="234" y="106" width="44" height="10" rx="5" fill="{{ icon_ink }}" opacity=".55"/>

    <!-- Neat level lid in vivid icon_mark (matching Folio's tab) -->
    <rect x="112" y="122" width="288" height="44" rx="16" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <rect x="112" y="122" width="288" height="44" rx="16" fill="{{ icon_mark }}"/>
  </g>
</svg>
