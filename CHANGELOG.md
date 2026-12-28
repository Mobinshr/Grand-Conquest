# Changelog

## 1.1.5 - اصلاح مالکیت فرماندهی یگان‌ها

- صدور فرمان حرکت زمینی و مأموریت هوایی/دریایی فقط برای یگان‌های تحت فرمان کشور بازیکن مجاز است.
- یگان‌های سایر کشورها همچنان برای بررسی وضعیت قابل انتخاب‌اند، اما فرمان‌های بازیکن مسیر و مأموریت هوش مصنوعی را تغییر نمی‌دهند.
- تست‌های رگرسیون برای جلوگیری از کنترل مستقیم یگان‌های لهستان و تأیید حفظ فرماندهی یگان‌های بازیکن اضافه شد.

## 1.1.4 - یکپارچگی نقشهٔ تاریخی و موقعیت یگان‌ها

- تبدیل نقشهٔ تاریخی ۱۹۳۹ به همان تصویرسازی Equirectangular مورد استفادهٔ استان‌ها و یگان‌ها.
- هم‌ترازسازی مختصات پایتخت‌های برلین، ورشو، پاریس و لندن با داده‌های مرجع نقشه.
- اصلاح رسم سوراخ‌های چندضلعی‌ها و جلوگیری از انتخاب کشور از داخل نواحی خالی نقشه.
- اصلاح تناسب بزرگ‌نمایی و کوچک‌نمایی و افزودن اعتبارسنجی سراسری مختصات نقشه.
- گسترش تست‌های خودکار برای نقشه، مسیر‌یابی، نبرد، هوش مصنوعی، تدارکات و ذخیره/بازیابی.

## 1.1.3 - روان‌تر شدن نقشه و خوانایی بهتر

- بهبود نمایش نقشهٔ تاریخی و مرزبندی کشورها با زوم بیشتر.
- کاهش بار رسم نقشه هنگام کشیدن با لمس و بازگرداندن جزئیات پس از پایان حرکت.
- افزودن شمارندهٔ زندهٔ FPS با امکان خاموش‌کردن از تنظیمات.
- بزرگ‌تر و خواناتر شدن نوشته‌ها و کنترل‌های صفحهٔ تنظیمات.


## 1.1.2 - Faster mobile world-map rendering
- Cache screen-space country and province geometry between redraws.
- Rebuild map geometry only when the viewport, zoom, camera position or source geometry changes.
- Reuse the same transformed country polygons for fill and border passes.
- Add regression coverage for cache reuse and camera-change invalidation.


## 1.0.7 - Reliable in-app Android updates
- Added download progress feedback and clearer action states in Settings.
- Opened the Android package installer automatically after a successful download.
- Resumed installation automatically after the user grants Android permission to install unknown apps.
- Added Java/Android runtime error checks and a browser fallback to the official APK URL.
- Added a regression test for detecting the official latest release and APK asset.

## 1.0.6 - Fullscreen display, mobile performance and readability
- Expanded the landscape viewport to fill the available screen width and remove pillarbox bars.
- Preprocessed historical map polygons once and culled off-screen geometry before drawing.
- Throttled moving-unit map notifications to 20 Hz and tactical proximity/capture checks to a short fixed interval.
- Increased the size of menu, gameplay, map-label and settings text for improved readability.

## 1.0.5 - In-app updater and expanded settings
- Added a GitHub Releases version checker and Android Download Manager based APK download from the Settings screen.
- Opened the Android package installer with read access to the downloaded APK; the user confirms the system install.
- Added current app version and Android version code to Settings.
- Expanded persistent game settings to ten options covering simulation speed, autosave cadence, confirmations, map visibility and event notifications.
- Added regression checks for all ten saved settings and semantic version comparison.

## 1.0.4 - Main menu and game startup flow
- Added a dedicated title screen with New Game, Continue, Settings, About and Exit actions.
- Continue is enabled only when the local save contains all required game-state sections.
- Added persistent settings for default simulation speed, daily autosave and new-game confirmation.
- Starting a new game warns about and removes the previous single-slot save when confirmation is enabled.
- Preserved the existing gameplay systems and versioned save format.

## 1.0.3 - Tactical command dashboard
- Rebuilt the lower command dock into separate country, selected-unit and operations cards.
- Added live strength and supply bars for land formations, plus a clearer operational status for selected units.
- Reorganized diplomacy, save/load and map controls into two compact rows to reduce toolbar crowding.
- Kept combat, movement, economy, diplomacy rules and the save format unchanged.

## 1.0.2 - Cartography and unit-counter refinement
- Added a restrained ocean-current layer, cartographic frame, compass, zoom readout and Persian unit legend.
- Reworked capital markers into clearer star glyphs and added a tactical reticle for the selected army.
- Refined infantry and armored-unit symbols and gave the air/naval counters a cleaner center detail.
- Added subtle depth to panels and buttons while preserving the existing strategy systems and save format.

## 1.0.1 - Visual polish
- Refined the strategic map presentation with subtle ocean depth, clearer borders and improved capital markers.
- Improved army, air-wing and fleet insignias, frontlines and map labels.
- Refreshed the Persian game HUD with a unified dark theme, softer panels and clearer button states.

## 1.0.0 - First major release milestone
- Set the first 1.0.0 release milestone while retaining the gameplay systems introduced through 0.12.0.
- Added the new Grand Conquest launcher icon to the Godot project and Android export preset.
- Changed GitHub publishing from prereleases to regular releases and marked the newest release as latest.


## 0.12.0 - Versioned local save and load
- Added a versioned JSON save file in application user storage.
- Persisted scenario clock, army positions/routes/supply, active wars and battles, occupied operational areas, economy stockpiles, AI cadence, diplomatic relations/truces and air/naval missions.
- Added Persian save/load controls and recovery validation for missing, corrupt or incompatible save files.
- Added round-trip tests that restore saved state into fresh manager instances.

## 0.11.0 - Bilateral diplomacy and truces
- Added data-driven bilateral relation scores and a country diplomacy panel.
- Added relation improvement, war declaration and peace offers connected to the combat engine.
- Added 30-day truces that prevent an immediate renewed declaration of war.
- Ending a war now releases armies from active battles between the two countries.
- Added regression coverage for starting relations, symmetric improvements, war/peace state, battle release and truce expiry.

## 0.10.0 - Basic air and naval operations
- Added data-driven sample air wings and naval fleets with independent map counters.
- Added separate selection, patrol orders and direct movement for aircraft groups and fleets.
- Added daily air and naval engagements between hostile forces with active missions inside engagement range.
- Added automated coverage for force loading, movement, reserve posture and air/naval combat.

## 0.9.0 - Basic economy and capital supply network
- Added data-driven daily production, storage capacity and stockpiles for supplies, fuel and manpower.
- Added capital-connected supply checks over friendly operational areas and daily resource consumption for connected armies.
- Added gradual supply loss for isolated armies; supply level now affects movement speed and combat effectiveness.
- Added economy summary and army supply state to the Persian interface, plus supply bars on covered map counters.
- Added regression coverage for production, storage, partial fulfilment, capital connectivity, isolation, consumption and supply-scaled combat.

## 0.8.0 - Connected operational-area movement
- Added breadth-first route finding over reciprocal operational-area adjacency links.
- Restricted land movement to connected areas owned by the unit country, controlled by it, or reachable through an active war.
- Changed player and AI movement to follow province-center waypoints and display the full route on the map.
- Added regression checks for network integrity, reachable and unreachable destinations, AI route use and incremental waypoint movement.

## 0.7.0 - Initial country command AI
- Added a data-driven country AI configuration with Germany as the player country and Poland as the initial AI-controlled country.
- Added deterministic, periodic target selection and direct movement orders toward the nearest eligible enemy unit at war.
- Kept the AI from issuing orders to destroyed, engaged, already-moving or player-controlled units.
- Added automated gameplay coverage for AI cadence, player-control isolation and enemy target selection.

## 0.6.2 - Operational-area control refinement
- Updated operational-area control when armies enter a new area.
- Preserved the scenario's initial territorial control before any movement orders.
- Added automated regression coverage for starting positions and capture after entry.

## 0.6.0 - Historical world map for September 1939
- Replaced hand-drawn schematic continents and 21 coarse country polygons with dated CShapes 2.0 country-boundary features valid on 1 September 1939
- Added a build-time downloader/converter that projects, simplifies and prepares the historical vector map for mobile rendering
- Added Web Mercator world rendering, country multi-polygons, interior holes and antimeridian wrapping
- Added map hit-testing against historical country polygons
- Added source-based capital coordinates and country labels
- Repositioned prototype German, Polish, French and British army counters around real European geography
- Repositioned the seven test operational sectors around Germany and Poland; these are not historical administrative provinces
- Added CShapes attribution and a separate CC BY-NC-SA 4.0 data-license notice
- Updated the automated Godot checks to validate the generated 1939 world map

## 0.5.0 - Map-first mobile interface
- Rebuilt the main HUD around a larger map viewport
- Replaced stacked country, province and army cards with one compact information dock
- Moved the country list into an optional horizontal drawer
- Simplified the header and grouped time controls beside the scenario date
- Added a dedicated compact command/status line
- Bumped Android version code and version name to 5 / 0.5.0

## 0.4.0 - Provinces, frontlines and Android build
- Added a province dataset for the Germany–Poland theatre
- Added province selection and controller details
- Added province ownership and capture when entered without defenders
- Added frontline rendering from province adjacency
- Set landscape mobile orientation
- Added Android ARM64 export preset and automated APK publishing workflow
- Added automated province and frontline assertions to gameplay tests

> Province borders and names remain schematic gameplay data, not a historically verified 1939 map.

## 0.3.0 - Combat and conquest prototype
- Added a starting war state for Germany and Poland
- Added proximity-based frontline battle detection
- Added daily combat rounds, casualties and unit destruction
- Added temporary movement lock while units are in battle
- Added capital coordinates and country capture checks
- Added occupied-country map coloring and capture notifications

## 0.2.0 - Army movement prototype
- Added a separate army data file and six sample units
- Added selectable unit markers with country colors
- Added a compact army information and command panel
- Added direct movement orders by tapping a destination
- Added movement lines, destination markers and unit status

## 0.1.0 - Initial prototype
- Initial Godot 4 project configuration
- Persian strategy-game interface
- Schematic global map with country selection
- Mouse and touch drag, zoom controls and map reset
- Scenario clock beginning on 1 September 1939
- Pause and 1x, 2x, 4x and 8x time speeds
