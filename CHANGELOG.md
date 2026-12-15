# Changelog

## 1.2.2 - 2026-12-15

### Fixed
- Fonts that cannot load (for example a LibSharedMedia font whose addon was removed) no longer leave the swing bar text, the glow text or the font menu preview blank: the text falls back to a readable font.

### Français

#### Corrections
- Les polices qui ne peuvent pas être chargées (par exemple une police LibSharedMedia dont l'addon a été supprimé) ne laissent plus le texte de la barre de swing, le texte du halo lumineux ou l'aperçu du menu des polices vide : le texte bascule sur une police lisible.

## 1.2.1 - 2026-12-12

### Tweak
- Fresh installs now start ready-to-play out of the box with our recommended Survival / weaving setup: **Clean + Ammo & Timer** bar (`18 px`, weapon icon, `14 / 12` thick-outline text), **Pill badge** range indicator above the bar, and **Two bars** melee timer in **While I swing, then MELEE READY** mode with the **Twin Blades** ready animation. Existing players keep their saved configuration untouched.

### Français

#### Améliorations
- Les nouvelles installations démarrent désormais directement prêtes à jouer avec la configuration recommandée pour Survie / weaving : barre **Clean + Ammo & Timer** (`18 px`, icône d'arme, texte `14 / 12` en contour épais), indicateur de portée **Pill badge** au-dessus de la barre, et barre de mêlée **Two bars** en mode **While I swing, then MELEE READY** avec l'animation **Twin Blades**. Les joueurs existants conservent leur configuration enregistrée sans modification.

## 1.2.0 - 2026-12-12

This update was built with today's **Survival Hunters** in mind, to make tracking your **melee swings** and weaving feel much smoother and more enjoyable in combat. Our goal is to let every hunter shape the addon as closely as possible to the way they like to play — whether you prefer a minimal bar, a dedicated melee timer, or a quick visual cue the instant your next melee hit is ready.

If you have ideas, tweaks, or suggestions to make Hunter Swing Forever even better, feel free to leave a comment directly on the **CurseForge** addon page — we read everything!

### New
- **Dedicated Melee bar (Two-bar mode)** tailored for Survival and melee weaving: stack a second gold melee timer above or below your Auto Shot bar, with configurable height, width, countdown, weapon icon, off-hand swing stripe, Raptor Strike queue highlight, out-of-reach dimming, and visibility rules (**While I swing**, **While I swing, then MELEE READY**, **In melee range in combat**, **Always in combat**, **Always**). Existing players keep their single-bar setup untouched and get a one-time popup to try the melee bar.
- **9 custom melee-ready animations**: **Double pulse**, **Letter glow**, **Text aura**, **Soul Burst**, **Arcane Reveal**, **Impact**, **Twin Blades**, **Ascension**, and **Celestial** — playing directly on **MELEE READY** (or inside the melee bar in bar-only modes) with adjustable duration, strict element-height bounds, and a **Test glow** button.
- **2 saved configs with Share (Export / Import)** and `/hsf 1` / `/hsf 2` shortcuts: keep two separate setups (for example Survival vs Marksmanship), name them, and share configs with other hunters via copy-paste strings (bar positions stay local to your screen).
- **Explicit Save button (Edit Mode style)**: tweak anything live, preview presets, or even click **Reset all settings** without losing your saved config; closing `/hsf` or switching configs with unsaved edits asks whether to **Save** or **Don't save**.
- **Redesigned Customize tab**: searchable sidebar, live pinned **Swinging** / **Ready** snapshots drawn by the real bar, 4 border styles (**Fine**, **Black outline**, **Outline + hard shadow**, **Separate blocks**) with custom border thickness and shadow offset, **Show the bar** idle visibility modes with configurable **Idle opacity**, and automatic support for **LibSharedMedia** fonts installed by other addons.

### Tweak
- Reworked Quick Setup and Customize preview cards to fit and center every bar + range layout cleanly inside its frame (including **Side wing** with non-overlapping two-line text and readable timers).
- Clicking anywhere on Customize sidebar category buttons or checkbox labels now responds cleanly.
- Reduced per-frame work on the bar update path by caching colour, alpha, and text writes.

### Bugfix
- Fixed unsaved edits and bar positions being overwritten or left behind when switching configs (`/hsf 1`, `/hsf 2`) or closing with **Don't save**.
- Fixed stale target range bands persisting after changing targets, lingering melee-ready glows after swapping weapons, and `autoRangedCombat` restore state being lost on failed restores or resets.
- Fixed ammo percentages and shots-to-kill estimates briefly reflecting the previous ammo or weapon after a gear swap.

### Français

Cette mise à jour a été pensée pour s'adapter aux **Chasseurs Survie** d'aujourd'hui et rendre le suivi du **melee swing** (et du melee weaving) beaucoup plus agréable et naturel en combat. L'idée est de donner à chaque chasseur la possibilité de configurer l'addon au plus proche de ce qu'il aime — barre épurée ou classique, une barre ou deux barres, styles de bordures, polices, ou alerte visuelle rapide dès que la mêlée est prête.

Si vous avez des suggestions ou des retours pour améliorer Hunter Swing Forever, n'hésitez pas à les laisser directement en commentaire sur la page **CurseForge** de l'addon !

#### Nouveautés
- **Barre de mêlée dédiée (mode Deux barres)** pensée pour la spé Survie et le weaving : empilez un second timer doré au-dessus ou en dessous de la barre d'Auto Shot, avec hauteur, largeur, compte à rebours, icône d'arme, suivi de la main gauche, mise en évidence de *Frappe du raptor*, atténuation hors portée et modes d'affichage (**While I swing**, **While I swing, then MELEE READY**, **In melee range, in combat**, **Always in combat**, **Always**). Les joueurs existants conservent leur configuration une barre par défaut avec une proposition unique à la mise à jour.
- **9 animations visuelles « Melee Ready »** créées sur mesure : **Double pulse**, **Letter glow**, **Text aura**, **Soul Burst**, **Arcane Reveal**, **Impact**, **Twin Blades**, **Ascension** et **Celestial**, déclenchées directement sur **MELEE READY** (ou dans la barre en mode barre seule), avec durée réglable, hauteur strictement contenue dans l'élément et bouton **Test glow**.
- **2 configurations enregistrées + Partage (Export / Import)** et raccourcis `/hsf 1` / `/hsf 2` : gardez deux setups distincts (par exemple Survie et Précision), renommez-les et partagez vos réglages par copier-coller sans déplacer la barre du destinataire.
- **Bouton `Save` explicite (façon Mode Édition)** : testez vos réglages ou même **Reset all settings** sans écraser votre configuration ; fermer `/hsf` ou changer de config avec des changements non enregistrés propose de sauvegarder ou d'annuler.
- **Refonte de l'onglet Customize** : barre latérale avec recherche, aperçus figés **Swinging** / **Ready** rendus par la vraie barre, 4 styles de bordures (**Fine**, **Black outline**, **Outline + hard shadow**, **Separate blocks**) avec épaisseur et décalage d'ombre réglables, modes d'affichage au repos avec **Idle opacity**, et détection automatique des polices **LibSharedMedia**.

#### Améliorations
- Recentrage exact des aperçus dans Quick Setup et Customize (plus de débordement sur **Side wing**, texte sur deux lignes lisible sans chevauchement et timers non tronqués).
- Correction des clics sur le texte des catégories de la barre latérale et des libellés de cases à cocher dans `/hsf`.
- Allègement du travail par frame en mettant en cache les mises à jour de couleur, d'opacité et de texte.

#### Corrections
- Correction des changements non enregistrés et des positions de barre lors du passage entre configurations (`/hsf 1`, `/hsf 2`) ou à l'annulation via **Don't save**.
- Correction d'une bande de portée conservée après un changement de cible, d'une animation persistante après un changement d'arme, et du suivi de restauration de `autoRangedCombat` après un échec ou un reset.
- Correction du pourcentage de munitions et de l'estimation des tirs restants qui pouvaient refléter l'ancien équipement juste après un changement d'arme ou de projectiles.

## 1.1.3 - 2026-12-04

### Bugfix
- Ammo capacity no longer falls back to the old bag inventory slots (`20..23`) when `ContainerIDToInventoryID` gives no answer; that bag is skipped instead of reading a wrong slot.

### Français

#### Corrections
- La capacité de munitions ne retombe plus sur les anciens emplacements de sacs (`20..23`) quand `ContainerIDToInventoryID` ne répond pas ; le sac est ignoré au lieu de lire un mauvais emplacement.

## 1.1.2 - 2026-11-29

### Bugfix
- Fixed ammo percentage ignoring equipped quivers and ammo pouches on WoW Classic Forever (`16001`) due to modern bag inventory slots (`31..34` via `ContainerIDToInventoryID` instead of `20..23`). Capacity now detects quivers (`bagType == 1`) and ammo pouches (`bagType == 2`) directly via `C_Container.GetContainerNumFreeSlots`, with `ContainerIDToInventoryID` as fallback.

### Français

#### Corrections
- Correction du pourcentage de munitions qui ignorait les carquois et gibernes équipés sur WoW Classic Forever (`16001`) à cause des nouveaux slots d'inventaire des sacs (`31..34` via `ContainerIDToInventoryID` au lieu de `20..23`). La capacité détecte désormais directement les carquois (`bagType == 1`) et gibernes (`bagType == 2`) via `C_Container.GetContainerNumFreeSlots`, avec `ContainerIDToInventoryID` en secours.

## 1.1.1 - 2026-11-29

### New
- Rebuilt `/hsf` into a two-tab window starting on **Quick Setup**: pick your bar layout (**Clean + Ammo & Timer**, **Clean + Timer**, **Clean Pure**, **Classic HSF**) and range indicator (**Pill badge**, **Full strip**, **Side wing**, **Mini gauge**) from live clickable visual preview cards, plus quick option checkboxes. Every fine-grained setting remains available in the **Customize** tab.

### Tweak
- In melee mode, the Clean bar now hides ammo and swaps its left weapon icon to your equipped main-hand melee weapon.
- Shifted the `/hsf` options window slightly upward so the live preview bar stays clearly visible below it while testing presets.

### Bugfix
- Fixed ammo icons failing to resolve when `GetInventoryItemTexture("player", 0)` returns a numeric FileDataID on Classic Forever (`16001`), which previously caused truncated `"Bullet..."` fallback text inside the Clean bar.

### Français

#### Nouveautés
- Refonte de `/hsf` en 2 onglets avec **Quick Setup** par défaut : choisissez votre style de barre (**Clean + Ammo & Timer**, **Clean + Timer**, **Clean Pure**, **Classic HSF**) et votre indicateur de portée (**Pill badge**, **Full strip**, **Side wing**, **Mini gauge**) via des cartes d'aperçu visuel cliquables, accompagnées des cases rapides. Tous les réglages fins restent dans l'onglet **Customize**.

#### Améliorations
- En mêlée, la barre Clean masque désormais les munitions et remplace son icône gauche par votre arme de mêlée équipée (main droite).
- La fenêtre `/hsf` est légèrement remontée afin de laisser la barre d'aperçu en direct bien dégagée dessous.

#### Corrections
- Correction de la détection d'icône de munitions lorsque `GetInventoryItemTexture("player", 0)` renvoie un FileDataID numérique sur Classic Forever (`16001`), ce qui affichait un texte de repli tronqué (`"Bullet..."`) dans la barre Clean.

## 1.1.0 - 2026-11-29

### New
- Reactive 20 Hz Forever range check with instant band switching: **MELEE** (`Wing Clip` reach), **DEAD ZONE**, **8–35 yd** distance steps, **MAX RANGE** (follows *Hawk Eye* and *Sniper Shot*), **SNIPER** (`1310785`) with **3 gold charge pips**, **HUNTER'S MARK** (`1130`), and **OUT OF RANGE**.
- 5 customizable range indicator styles in `/hsf` (**Pill badge**, **Full strip**, **Side wing**, **Mini gauge**, **Classic text**) and 7 placements including **Detached (drag)** so you can move the range badge freely.
- New **Clean (Épuré)** single-bar layout with embedded weapon / Auto Shot / Aimed Shot icon, inside ammo and countdown text, and zero bottom clutter (ammo and timer remain individually toggleable).
- One-time update style chooser popup (`/hsf welcome` or **Style chooser** in `/hsf`): existing players keep their Classic HUD untouched and can preview and switch to **Clean + Range Pill** in one click.
- Optional **Stop melee in DZ** toggle (`autoRangedCombat` set to `0` in Melee / Dead Zone and restored to `1` outside and on logout).

### Tweak
- Added a `0.3 s` target-switch settle guard for far range bands to prevent brief `OUT OF RANGE` flashes when swapping targets.
- Added combat-block protection (`ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN`) around item and interact range probes, with per-frame memoization for minimal CPU overhead.
- Range indicator now shows cleanly when idle even before firing your first Auto Shot after login.

### Français

#### Nouveautés
- Vérification de portée Forever ultra-réactive (**20 Hz**) avec bascule instantanée : **MELEE** (portée réelle *Coupure d'ailes*), **DEAD ZONE**, paliers **8–35 yd**, **MAX RANGE** (suit *Œil de faucon* et *Tir de précision*), **SNIPER** (`1310785`) avec **3 pips dorés**, **HUNTER'S MARK** (`1130`) et **OUT OF RANGE**.
- 5 styles d'indicateur de portée personnalisables dans `/hsf` (**Pill badge**, **Full strip**, **Side wing**, **Mini gauge**, **Classic text**) et 7 positions dont **Detached (drag)** pour déplacer le badge librement.
- Nouveau layout **Clean (Épuré)** sur une seule barre avec icône d'arme / Auto Shot / Visée encastrée à gauche, munitions et chrono intégrés dans la barre, et sans éléments superflus dessous.
- Fenêtre unique de choix de style à la mise à jour (`/hsf welcome` ou bouton **Style chooser** dans `/hsf`) : l'ancien HUD Classique est conservé par défaut et le passage au mode **Clean + Range Pill** se fait en 1 clic.
- Option **Stop melee in DZ** (`autoRangedCombat` basculé à `0` en Mêlée / Dead Zone et restauré à `1` en dehors et à la déconnexion).

#### Améliorations
- Ajout d'une grâce de `0,3 s` au changement de cible sur les bandes lointaines pour éviter tout flash `OUT OF RANGE`.
- Protection contre les blocages en combat (`ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN`) sur les checks d'objets/interaction et mémoïsation par frame.
- L'indicateur de portée s'affiche désormais dès le ciblage même avant le premier Auto Shot après connexion.

## 1.0.2 - 2026-11-29

### New
- Native read-only OpenMap integration (`OpenMapAPI`): ammo vendor pins display seamlessly across zone borders and stay above OpenMap's stitched map layers.
- Capital city ammo vendors (Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff, Undercity) now also project onto their surrounding zone maps.

### Tweak
- Rebuilt world map vendor pins as lightweight viewport-culled pooled frames on `WorldMapFrame:GetCanvas()` (instant draw on map open, zero taint, constant on-screen icon size when zooming out).
- Eliminated per-frame closure allocations during world map zoom/pan and added a stationary cache on the minimap (`~0.05 ms/frame` average).
- Multi-ammo vendors now display the bullet icon when a gun is equipped.

### Bugfix
- Fixed the `/hsf` options window: restored the panel title, sliders, dropdown spacing, and non-overlapping Timing checkboxes.
- Fixed world map ammo vendor pins failing to appear or intermittently disappearing when opening or zooming out of the map.
- Fixed minimap vendor pin axis orientation and added a zoom-diameter fallback when `C_Minimap.GetViewRadius` is unavailable.

### Français

#### Nouveautés
- Intégration native en lecture seule d'OpenMap (`OpenMapAPI`) : les pins de vendeurs de munitions s'affichent sans coupure entre les zones et restent au-dessus des couches de carte OpenMap.
- Les vendeurs des capitales (Hurlevent, Forgefer, Darnassus, Orgrimmar, Pitons-du-Tonnerre, Fossoyeuse) apparaissent désormais aussi sur la carte de leur zone environnante.

#### Améliorations
- Refonte des pins de carte du monde en frames poolées avec culling par viewport sur `WorldMapFrame:GetCanvas()` (affichage instantané à l'ouverture, zéro taint, taille constante au dézoom).
- Suppression des allocations par frame au zoom/dézoom et ajout d'un cache d'immobilité sur la minicarte (`~0,05 ms/frame` en moyenne).
- Les vendeurs multi-munitions affichent désormais l'icône de balle lorsqu'un fusil est équipé.

#### Corrections
- Correction de la fenêtre d'options `/hsf` : titre, curseurs, espacement des menus déroulants et cases Timing sans chevauchement.
- Correction des pins de carte du monde qui n'apparaissaient plus ou disparaissaient à l'ouverture ou au dézoom.
- Correction de l'orientation des axes sur la minicarte et ajout d'un fallback de rayon de vue quand `C_Minimap.GetViewRadius` est absent.

## 1.0.1 - 2026-11-26

Major Auto Shot timing accuracy update aligned with WoW Forever mechanics.

- Ignore fake movement bursts (including during Aimed Shot casts) by confirming real movement via speed or a 30 ms hold filter.
- Jump shots stay marked as moving from jump press until landing (`IsFalling` with a 0.1 s jump grace), starting the stand-still window cleanly on touchdown.
- Account for server stop-seen latency (`ping + 0.06 s`) when predicting 0.5 s retry ticks after stopping, and honor refusals up to 0.5 s before the windup.
- Track accepted manual `!Auto Shot` presses so the bar immediately shows the active windup instead of waiting for the next server retry tick.
- Anchor interrupted windups directly on the cancel event so the next retry aligns 0.5 s later, and anchor cold starts when starting Auto Shot from rest (pulls, post-Aimed Shot).
- Deduplicate and filter quiet Auto Shot failures by cast ID (ignoring spam presses, same-frame stop/start macro flickers, channeling, and missing/dead targets), and detect range/facing/line-of-sight holds.
- Track Rapid Fire and Quick Shots haste immediately in combat, shrinking the windup mid-cycle and restoring unhasted speed when the buff expires.
- Handle loss of control (`HasFullControl`, excluding taxis) without falsely marking movement or triggering Feign Death resets.
- Feign Death now restarts the Auto Shot swing at cast time using the current swing speed instead of waiting for get-up + 0.15 s.

### Français

Grosse mise à jour de précision du timer Auto Shot, recalée sur le comportement réel de WoW Forever.

- Ignore les fausses rafales de mouvement (y compris pendant l'incantation de Visée) en confirmant les vrais déplacements par la vitesse ou un seuil de 30 ms.
- Les tirs en saut restent considérés en mouvement dès l'appui sur Saut jusqu'à l'atterrissage (`IsFalling` avec 0,1 s de marge), et la fenêtre d'immobilité repart proprement au contact du sol.
- Prend en compte le délai serveur de prise en compte de l'arrêt (`ping + 0,06 s`) pour les relances toutes les 0,5 s, et recale aussi les refus survenant jusqu'à 0,5 s avant la mise en joue.
- Suit les appuis manuels acceptés sur `!Auto Shot` pour afficher immédiatement la mise en joue active au lieu d'attendre la prochaine relance serveur.
- Recale les mises en joue annulées par un mouvement directement sur l'interruption (relance 0,5 s plus tard) et ancre les départs à froid depuis l'arrêt (pulls, sortie de Visée).
- Déduplique et filtre les refus silencieux d'Auto Shot par identifiant de sort (ignore les appuis répétés, les macros stop/start dans la même image, les canalisations et l'absence de cible vivante), et détecte les blocages de portée, d'orientation ou de ligne de vue.
- Suit Tir rapide et Quick Shots immédiatement en combat, raccourcissant la mise en joue en cours de cycle et rétablissant la vitesse normale à la fin du buff.
- Gère les pertes de contrôle (`HasFullControl`, hors taxi) sans fausser la détection de mouvement ni déclencher Feindre la mort.
- Feindre la mort relance désormais le cycle Auto Shot au lancement du sort à la vitesse actuelle au lieu d'attendre le lever + 0,15 s.

## 1.0.0 - 2026-11-25

First public release: an Auto Shot rhythm bar for hunters on WoW Forever, plus ammo
vendors on the map.

### The bar

- Shows one Auto Shot swing at a glance: **MOVE** (green) with a countdown to the red
  window, **STAND STILL** (red) for the last part of the swing, and **STOP** when you are
  moving exactly where you must stand.
- The red window at the end of the bar is exactly the time you have to stand still.
- A slim second bar under the main one fills over that window, stays full when the shot
  leaves and turns grey when you run between shots.
- Late shots keep talking: **STAND STILL**, **STOP**, **TOO CLOSE** or **OUT OF RANGE**
  while a shot waits for you.
- **MELEE** (gold) and **TOO CLOSE** so the bar never disappears in close combat.
- The stand-still time is learned from your own shots (median of the last nine), so the
  red window follows your latency; until three shots are learned it uses 0.5 s plus your
  ping.
- A late shot is predicted the way the game retries it: Auto Shot is tried again 0.5 s
  after a refusal, so the bar waits for that retry instead of promising a shot you cannot
  make. A melee swing restarts the Auto Shot swing, and the stand-still time follows ranged
  haste (Rapid Fire, Quick Shots). After Feign Death, your first move or jump restarts the
  Auto Shot swing at the weapon's base speed + 0.15 s. Each of the four can be turned off in
  the options.
- The stand-still time is learned from shots without a temporary haste buff, so Rapid Fire
  and Quick Shots do not pull it down; under the buff the window shrinks by the haste.
- No STOP in the last 0.1 s before the shot: a move that late no longer stops it.

### Extras

- Range check with a distance estimate (`20-25 yd` or `~23 yd`). The range no longer shows
  OUT OF RANGE when the game hides the range in combat: an unreadable range now stays
  unknown instead of guessing.
- Shots-to-kill estimate from the target's health and your average shot.
- Ammo left as a percentage or a count, coloured by how much is left.
- 139 ammo vendors pinned on the world map and the minimap, coloured by faction, with a
  tooltip showing what they sell and a click to set a waypoint.
- `/hsf timing` now also reports the Auto Shot tries the game refused (how many, and how
  long before the shot) and the haste seen (your swing speed against the weapon's).

### Options and commands

- Options window with layouts, fonts, colours, the stand-still window and every toggle;
  also reachable from Options -> AddOns -> Hunter Swing Forever -> Open settings.
- Lock, unlock, drag or reset the bar position.
- Commands: `/hsf`, `/hunterswing`, and `/hsf reset`, `lock`, `unlock`, `move`, `range`,
  `moving`, `timing`, `probe`.
- Settings are stored in the `HunterSwingForeverDB` saved variable.

### Notes

- No dependency: the bundled fonts are under the SIL OFL (see `NOTICE.md`), and the vendor
  data comes from pfQuest and Wowhead facts (see `NOTICE.md`).
- The bar is hunter-only; the options window and the commands work on any class.

### Français

Première version publique : une barre de rythme Auto Shot pour les chasseurs sur WoW
Forever, avec les vendeurs de munitions sur la carte du monde.

#### La barre

- Montre un tir automatique d'un coup d'œil : **MOVE** (vert) avec un compte à rebours vers
  la fenêtre rouge, **STAND STILL** (rouge) pour la dernière partie du tir, et **STOP**
  quand vous bougez exactement là où il faut s'arrêter. Les textes de la barre sont en
  anglais, comme dans le reste de l'addon.
- La fenêtre rouge à la fin de la barre est exactement le temps pendant lequel il faut
  rester immobile.
- Une fine seconde barre sous la barre principale se remplit pendant cette fenêtre, reste
  pleine quand le tir part et devient grise quand vous courez entre deux tirs.
- Les tirs en retard continuent de parler : **STAND STILL**, **STOP**, **TOO CLOSE** ou
  **OUT OF RANGE** pendant qu'un tir attend.
- **MELEE** (doré) et **TOO CLOSE** pour que la barre ne disparaisse jamais au contact.
- Le temps d'immobilité est appris de vos propres tirs (médiane des neuf derniers), donc la
  fenêtre rouge suit votre latence ; avant trois tirs appris, elle vaut 0,5 s plus votre
  ping.
- Un tir en retard est prédit comme le jeu le retente : Auto Shot est retenté 0,5 s après un
  refus, donc la barre attend ce nouvel essai au lieu de promettre un tir impossible. Un
  coup au corps à corps relance le tir automatique, et le temps d'immobilité suit la hâte à
  distance (Rapid Fire, Quick Shots). Après Feindre la mort, le premier déplacement ou saut
  relance le tir automatique à la vitesse de base de l'arme + 0,15 s. Chacun des quatre se
  désactive dans les options.
- Le temps d'immobilité est appris sur les tirs sans buff de hâte temporaire, pour que Rapid
  Fire et Quick Shots ne le faussent pas ; sous le buff, la fenêtre rétrécit avec la hâte.
- Plus de STOP dans les 0,1 dernière seconde avant le tir : un mouvement aussi tardif ne
  l'empêche plus.

#### En plus

- Vérification de portée avec une estimation de distance (`20-25 yd` ou `~23 yd`). La
  portée n'affiche plus OUT OF RANGE quand le jeu cache la portée en combat : une portée
  illisible reste inconnue au lieu d'être devinée.
- Estimation du nombre de tirs pour tuer, à partir de la vie de la cible et de votre tir
  moyen.
- Munitions restantes en pourcentage ou en nombre, colorées selon ce qu'il reste.
- 139 vendeurs de munitions sur la carte du monde et sur la minicarte, colorés par faction,
  avec une infobulle sur ce qu'ils vendent et un clic pour poser un point de passage.
- `/hsf timing` indique aussi les tirs automatiques que le jeu a refusés (combien, et
  combien de temps avant le tir) et la hâte vue (votre vitesse de tir face à celle de
  l'arme).

#### Options et commandes

- Fenêtre d'options avec dispositions, polices, couleurs, fenêtre d'immobilité et tous les
  réglages ; aussi accessible par Options -> AddOns -> Hunter Swing Forever -> Open
  settings.
- Verrouiller, déverrouiller, déplacer ou réinitialiser la position de la barre.
- Commandes : `/hsf`, `/hunterswing`, et `/hsf reset`, `lock`, `unlock`, `move`, `range`,
  `moving`, `timing`, `probe`.
- Les réglages sont stockés dans la variable sauvegardée `HunterSwingForeverDB`.

#### Remarques

- Aucune dépendance : les polices fournies sont sous SIL OFL (voir `NOTICE.md`) et les
  données des vendeurs viennent de pfQuest et de Wowhead (voir `NOTICE.md`).
- La barre est réservée aux chasseurs ; la fenêtre d'options et les commandes marchent avec
  toutes les classes.
