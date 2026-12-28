<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Downloads</title>
  <desc>An inbox tray seen from the front: a dark back well, a pale sheet sliding in, a gradient front lip with a scoop notch, and a bold download arrow descending into the tray, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="trayFront" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -258)">
    <!-- Back well of the inbox tray (vivid mark shaded slightly, like Chromium/Folio) -->
    <rect x="88" y="182" width="336" height="232" rx="22" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="88" y="182" width="336" height="232" rx="22" fill="{{ icon_mark }}"/>
    <rect x="88" y="182" width="336" height="232" rx="22" fill="{{ icon_shadow }}" opacity=".28"/>

    <!-- Pale sheet inside the tray -->
    <rect x="124" y="152" width="264" height="196" rx="16" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="124" y="152" width="264" height="196" rx="16" fill="{{ icon_paper }}"/>
    <rect x="158" y="256" width="84" height="14" rx="7" fill="{{ icon_ink }}" opacity=".45"/>
    <rect x="270" y="256" width="84" height="14" rx="7" fill="{{ icon_ink }}" opacity=".45"/>

    <!-- Bold sculptural download arrow in icon_mark -->
    <path d="M232 92Q232 78 246 78H266Q280 78 280 92V188H318Q332 188 323 200L267 268Q256 281 245 268L189 200Q180 188 194 188H232Z" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M232 92Q232 78 246 78H266Q280 78 280 92V188H318Q332 188 323 200L267 268Q256 281 245 268L189 200Q180 188 194 188H232Z" fill="{{ icon_mark }}"/>

    <!-- Front lip of the tray with curved center scoop -->
    <path d="M88 296Q88 276 108 276H182Q196 276 202 289L212 310Q218 322 232 322H280Q294 322 300 310L310 289Q316 276 330 276H404Q424 276 424 296V394Q424 414 404 414H108Q88 414 88 394Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M88 296Q88 276 108 276H182Q196 276 202 289L212 310Q218 322 232 322H280Q294 322 300 310L310 289Q316 276 330 276H404Q424 276 424 296V394Q424 414 404 414H108Q88 414 88 394Z" fill="url(#trayFront)"/>
    <rect x="208" y="368" width="96" height="14" rx="7" fill="{{ icon_shadow }}" opacity=".35"/>
  </g>
</svg>
