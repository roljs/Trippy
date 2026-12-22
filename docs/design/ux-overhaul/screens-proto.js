// Extra steps that only the clickable prototype needs, and the five flows
const step = (id, html) => add('Prototype', id, id, '', html);
const cut = (h, ...ids) => ids.reduce((s, i) => s.replaceAll(` data-go="${i}"`, ''), h);

// 1. Add a flight with a boarding pass
step('p-flights', PLANS('Flights', F1, { fab: 'p-add' }));
step('p-add', PLANS('Flights', F1, { over: MENU([MI('plane', 'Flight', 'p-new'), MI('bed', 'Stay', 'stay-edit'), MI('compass', 'Activity', 'act-new')], '<div class="ttl"><div><b>Add to Lisbon with friends</b></div></div>') }));
const PF = (v, go) => SHEET(v ? 'United 144' : 'Add flight', (v ? `<div class="two">${FIELD('Airline', 'United')}${FIELD('Flight number', '144')}</div>${FIELD('From', 'Porto (OPO)', { r: 'pin' })}<div class="two">${FIELD('Departs', 'Sat, Dec 26', { r: 'cal' })}${FIELD('Time', '11:10 AM', { r: 'clock' })}</div><div class="dur">8 h 10 min</div>${FIELD('To', 'Newark (EWR)', { r: 'pin' })}<div class="two">${FIELD('Arrives', 'Sat, Dec 26', { r: 'cal' })}${FIELD('Time', '2:20 PM', { r: 'clock' })}</div>` : G('p-filled', `<div style="display:grid;gap:12px">${cut(FLIGHT(0, ''), 'loc')}</div>`)) + LIST(SWITCH('Add transfer to the airport', '', 0), SWITCH('Add transfer from the airport', '', 0)) + BOOK('Planned'), { tabs: TABG('Details', go === 'p-pass' ? 1 : 0, ['', '', v ? go : '']), foot: v ? G(go === 'p-pass' ? 'p-added' : 'p-added-plain', B('primary wide', 'Save')) : B('primary wide', 'Save') });
step('p-new', PF(0));
step('p-filled', PF(1, 'p-docs'));
step('p-filled2', PF(1, 'p-pass'));
step('p-docs', SHEET('United 144', DOCSP('', '', ['', 'p-pass']) + LINKSP('<p class="muted">Check-in pages, maps, menus.</p>'), { tabs: TABG('docs', 0, ['p-filled', '', '']), foot: G('p-added-plain', B('primary wide', 'Save')) }));
step('p-pass', SHEET('United 144', DOCSP(DOC('flight', 'Boarding pass Kim', 'Boarding pass', 1)) + LINKSP('<p class="muted">Check-in pages, maps, menus.</p>'), { tabs: TABG('docs', 1, ['p-filled2', '', '']), foot: G('p-added', B('primary wide', 'Save')) }));
step('p-added-plain', PLANS('Flights', F1 + F2, { toast: 'United 144 added' }));
step('p-added', PLANS('Flights', F1 + F2.replace(/(<button[^>]*class="chip[^"]*"[^>]*>(?:(?!<\/button>)[\s\S])*LK4T9B<\/button>)/, '$1' + G('viewer-doc', CH('clip', 'Boarding pass'))), { top: 260, toast: 'United 144 added' }));

// 3. Plan a dinner on day 3
const D3 = { on: 2, d: 'Tue, Dec 22', b: { today: 1, stops: 4, fix: 0 }, a: 8, n: 14 };
step('addmenu3', DAY({ ...D3, items: TUE, over: MENU([MI('compass', 'Activity', 'p-meal'), MI('plane', 'Flight', 'flight-new'), MI('bed', 'Stay', 'stay-edit')], '<div class="ttl"><div><b>Add to Tue, Dec 22</b></div></div>') }));
const MEAL = v => SHEET('Add activity', (v ? FIELD('Title', 'Dinner at Tasca do Vale') : G('p-meal2', TITLED)) + FIELD('Category', v ? 'Food &amp; Dining' : 'Attraction', { r: 'down' }) + (v ? `<div class="chips">${CH('', 'Breakfast', 'line')}${CH('', 'Lunch', 'line')}${CH('check', 'Dinner', 'on')}</div>` : '') + (v ? DAYF('Tue, Dec 22', '7:30 PM', '9:00 PM') : DAYF('Tue, Dec 22', '3:30 PM', '')) + cut(LOC('Location', v ? 'Rua do Vale 8, Lisbon' : ''), 'loc') + BOOK('Planned'), { tabs: TA(0), foot: v ? G('p-day3', B('primary wide', 'Save')) : B('primary wide', 'Save') });
step('p-meal', MEAL(0));
step('p-meal2', MEAL(1));
step('p-day3', DAY({ ...D3, items: [...TUE, ['dining', 'Dinner at Tasca do Vale', '7:30 – 9:00 PM', 19.5, 21]], top: 300, b: { today: 1, stops: 5, fix: 0 }, toast: 'Dinner at Tasca do Vale added' }));

// 5. Switch trips and invite someone
const MX = (o = {}) => cut(PHONE({ hd: HEAD(STRIPG(0, 12, ['Fri', 'Sat', 'Sun', 'Mon']), { name: 'Weekend in Mexico City', sub: 'Feb 12 – 15, 2027' }).replace('data-go="tripmenu"', 'data-go="mx-menu"'), bar: DBAR('Fri, Feb 12', { fix: 0, stops: 3 }), body: TIME(9, 13, [['attraction', 'Anthropology Museum', '11:00 AM – 1:30 PM', 11, 13.5], ['dining', 'Lunch in Polanco', '2:00 PM', 14, 15.2], ['entertainment', 'Lucha libre', '7:30 – 10:00 PM', 19.5, 22]]), nav: 'Day', ...o }), 'daylist', 'itin-full', 'route', 'suggest', 'day', 'itin', 'flights', 'addmenu');
step('mx', MX());
step('mx-menu', MX({ over: `<div class="over drop r"><div class="menu">${MI('text', 'Trip details &amp; notes')}${MI('share', 'Invite people', 'mx-invite')}${MI('group', 'Link to a group')}${MI('photo', 'Photos')}${MI('cloud', 'Save for offline')}${MI('out', 'Export')}<hr>${MI('photo', 'Show picture')}</div></div>` }));
const INVMX = (t, go) => INV('Weekend in Mexico City', t, go).replace(/K6GF Z1M4/, 'M4TQ 8R2D').replace(/<button[^>]*class="prow[^"]*"[^>]*>(?:(?!<\/button>)[\s\S])*<b>Jo<\/b>[\s\S]*?<\/button>/, '');
step('mx-invite', INVMX('', 'mx-invited'));
step('mx-invited', INVMX('Invite code copied', 'mx-invited'));
step('invited', INV('Lisbon with friends', 'Invite code copied'));

// Learning by hand
SCR['ui-list'].html = SCR['ui-list'].html.replace('data-go="day"', 'data-go="u-day"');
step('u-day', SCR['ui-coach'].html.replace('data-go="wallet"', 'data-go="u-wallet"').replace(/ data-go="(switcher|tripmenu|account|day|day3|itin|flights|trips|daylist|itin-full|route|suggest|act-edit|flight-edit)"/g, ''));
step('u-wallet', SCR.wallet.html.replaceAll('data-go="viewer-doc"', 'data-go="ui-doc"'));

// Each flow: a name, and its steps as [screen, what to do, next screen]
const FLOWS = [
  ['First start: plan with your AI', [['signin', 'Sign in', 'start'], ['start', 'Choose Plan a trip with my AI', 'ai-pick'], ['ai-pick', 'Choose Claude. Others work too', 'ai-claude'], ['ai-claude', 'Read the steps, then tap Open Claude', 'o-claude'], ['o-claude', 'Everything is filled in. Add it', 'consent'], ['consent', 'Allow it on Trippy\'s own page. Then you switch back to Trippy yourself', 'ai-connected'], ['ai-connected', 'Trippy noticed by itself. Go on', 'ai-trip'], ['ai-trip', 'Copy the request', 'ai-trip2'], ['ai-trip2', 'It is copied. Now go to Claude', 'o-paste1'], ['o-paste1', 'You paste it in Claude and send', 'o-chat1'], ['o-chat1', 'Claude planned it. You switch back', 'ai-watch'], ['ai-watch', 'Open the trip', 'ai-day'], ['ai-day', 'Now ask for a change', 'ai-change'], ['ai-change', 'Copy the request', 'ai-change2'], ['ai-change2', 'Go to Claude again', 'o-paste2'], ['o-paste2', 'Paste and send', 'o-chat2'], ['o-chat2', 'Switch back to see it', 'ai-changed'], ['ai-changed', 'The changes are outlined. Finish', 'ai-finish'], ['ai-finish', 'Done. Connected, tested and ready', '']]],
  ['First start: no assistant yet', [['start', 'Choose Plan a trip with my AI', 'ai-pick'], ['ai-pick', 'Scroll down to I don\'t have one yet', 'ai-none'], ['ai-none', 'Get Muse', 'o-store-muse'], ['o-store-muse', 'Install it', 'ai-back-muse'], ['ai-back-muse', 'Trippy remembered. Connect Muse', 'ai-ask'], ['ai-ask', 'Copy the message', 'ai-ask2'], ['ai-ask2', 'It is copied. Now go to Muse', 'o-muse-paste'], ['o-muse-paste', 'You paste it in Muse and send', 'o-muse'], ['o-muse', 'Open the sign-in page', 'consent'], ['consent', 'Allow it', 'ai-connected'], ['ai-connected', 'Connected. The test trip follows as in the first task', '']]],
  ['First start: learn by hand', [['start', 'Choose Show me around first', 'ui-list'], ['ui-list', 'Take the first task', 'u-day'], ['u-day', 'Tap the wallet at the top', 'u-wallet'], ['u-wallet', 'Tap Alfama House', 'ui-doc'], ['ui-doc', 'One task done. Go on', 'ui-list2'], ['ui-list2', 'Done. The other tasks are in the list of this demo', '']]],
  ['Add a flight with its boarding pass', [['p-flights', 'Tap the add button', 'p-add'], ['p-add', 'Choose Flight', 'p-new'], ['p-new', 'Tap the fields. They fill in for you', 'p-filled'], ['p-filled', 'Open Docs & Links', 'p-docs'], ['p-docs', 'Tap Add file', 'p-pass'], ['p-pass', 'Save the flight', 'p-added'], ['p-added', 'Done. The boarding pass is one tap away', '']]],
  ['Find tonight\'s hotel confirmation', [['day', 'Open the Travel Wallet at the top', 'wallet'], ['wallet', 'Tap Alfama House', 'viewer-doc'], ['viewer-doc', 'Done. Code and QR are on screen', '']]],
  ['Plan a dinner on day 3', [['day', 'Go to Tuesday in the day strip', 'day3'], ['day3', 'Tap the add button', 'addmenu3'], ['addmenu3', 'Choose Activity', 'p-meal'], ['p-meal', 'Tap the title. The rest fills in for you', 'p-meal2'], ['p-meal2', 'Save it', 'p-day3'], ['p-day3', 'Done. Dinner is on Tuesday\'s timeline', '']]],
  ['Join a group from an invite', [['landing', 'Join the trip', 'landing-signin'], ['landing-signin', 'Sign in or continue as a guest', 'join-party'], ['join-party', 'Your trip is picked already. Join', 'group-joined'], ['group-joined', 'Tap Maya to see both plans', 'day-both'], ['day-both', 'Done. Both parties in one day', '']]],
  ['Switch trips and invite someone', [['day', 'Tap the trip name', 'switcher'], ['switcher', 'Choose Weekend in Mexico City', 'mx'], ['mx', 'Open the 3-dots menu', 'mx-menu'], ['mx-menu', 'Choose Invite people', 'mx-invite'], ['mx-invite', 'Share the link or copy the code', 'mx-invited'], ['mx-invited', 'Done. The invite is ready to send', '']]],
];
