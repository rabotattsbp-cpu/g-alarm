# G Alarm 0.3 — обязательные испытания на iPhone

Статус всех испытаний на устройстве: НЕ ПРОВЕДЕНЫ. До их прохождения не использовать как единственный будильник. Ставить резервный системный будильник.

| Проверка | Ожидаемый результат |
|---|---|
| Разрешение AlarmKit / отказ | При отказе нет ложного подтверждения, архив сохранён |
| Разовый сигнал через 2 минуты | Системный звук и кнопка остановки, после остановки разовый сигнал выключен |
| Заблокированный экран | Системный сигнал слышен |
| Беззвучный режим и Focus | Системный сигнал слышен |
| Авиарежим | Сигнал не зависит от сети |
| Принудительно закрыть приложение | Сигнал срабатывает независимо от приложения |
| Перезагрузить iPhone | Проверить сохранение расписания и срабатывание |
| Недельный повтор | После остановки сохраняется следующий повтор |
| Изменение и удаление | Старый сигнал отменён, не возникает лишних сигналов |
| Авария во время замены | При следующем открытии происходит согласование с системным списком; при неизвестном состоянии выводится предупреждение |
| Смена часового пояса, переход летнего времени | Проверить фактическое поведение относительного расписания |
| Запрет разрешения после создания | Предупреждение; повторная проверка после разрешения |

## Новые обязательные испытания 0.3 (не проведены)

| Проверка | Ожидаемый результат |
|---|---|
| Обновление с 0.2 | Старые записи и расписания сохранены, откладывание выключено |
| Откладывание 5/10/15 минут | Звук прекращается и повторно срабатывает после выбранного интервала |
| Повторное откладывание | Каждый раз новый корректный отсчёт |
| Блокировка / Focus / авиарежим / закрытие приложения после откладывания | Повторный системный сигнал срабатывает |
| Live Activity / Dynamic Island | Обратный отсчёт соответствует системному времени, не идёт вверх после нуля |
| Отключённые Live Activities до создания | Ошибка при попытке планирования с откладыванием; без откладывания обычный сигнал доступен |
| Отключение Live Activities после планирования | Проверить фактическое срабатывание; при провале блокировать выпуск |
| Остановка разового / недельного сигнала после откладывания | Нет лишних повторов; недельное расписание сохраняется |
| Редактирование и удаление в ходе обратного отсчёта | Проверить отсутствие старых повторных сигналов |
| Смена суток, часового пояса | Шапка меняется по местному времени |
| Dynamic Type, VoiceOver | Читаемость элементов интерфейса и отсчёта |

Отдельный будущий этап: реальная погода, домашние виджеты, голосовые команды, утренняя сводка. Не включать в релиз до проверки.

## 0.4 — дополнительные обязательные испытания
- Команда с ближайшим временем, завтра после/до указанного часа; смена дня, часового пояса, переход минуты при запросе разрешения, повторная проверка даты при подтверждении. Отмена не должна создавать сигнал. Неизвестный и отрицательный текст — отказ без изменения списка.
- Диктовка на русском через клавиатуру; Siri и Shortcuts должны открывать подтверждение с верным текстом; Action Button через Shortcut, запуск при заблокированном телефоне и после выгрузки приложения. Проверить, что случайный внешний URL не может поставить сигнал.
- Оба размера QuickAlarmWidget: открытие редактора, отмена без создания, отсутствие конфликтов с Live Activity и редактором, который уже открыт.
- WeatherKit после активации capability: корректный город/страна, неоднозначный город, отсутствие сети/entitlement, наличие знака и ссылки Apple, истечение 30 минут, стабильность основного будильника при погодном сбое. Без разрешения на геолокацию запрос не должен появляться.
- Повторить все предыдущие тесты на физическом iPhone, включая выключенный звук, Focus, авиарежим и перезапуск. Не полагаться на G Alarm как на единственный будильник до прохождения.

## Дополнительные обязательные проверки 0.5 (не выполнены)
- Сборка с iOS SDK; корректность NSCalendarsFullAccessUsageDescription в итоговом Info.plist.
- Чистая установка: до нажатия «Показать сводку» нет запроса календаря; отказ не приводит к ложному отсутствию встреч; разрешение, отзыв, повторное открытие.
- События на весь день, начавшиеся ранее, завершившиеся, переход через полночь, смена часового пояса, обновление календаря и переход в фон. Включение сводки не меняет системные будильники.
- Озвучивание на русском, остановка, фон, входящий звонок, Bluetooth, отсутствие русского голоса, одновременный системный будильник. Не включать автоматическое озвучивание до проверок.
- Команды «Джи, разбуди меня завтра в семь утра», «будильник на восемь вечера», некорректное «19 утра», отказ от подтверждения. Проверить реальные фразы Siri/диктовки.

## 0.7 — проверка подтверждения отмены (обязательно на iPhone)
- Сохранить неизменённый активный сигнал: системный идентификатор не меняется, второй сигнал не появляется.
- Смоделировать задержку/ошибку отмены: журнал остаётся незавершённым, успешное сохранение не показывается до подтверждения отсутствия старого ID.
- Новый сигнал успел сработать до отмены старого: старый не отменяется, если повторное чтение обнаружило отсутствие нового ID.
- Новый сигнал исчез после подтверждённой отмены старого: запись остаётся выключенной, приложение не планирует сигнал повторно скрытно.
- Проверить смену разрешения и устаревшие данные интерфейса при удалении.
- Принудительное завершение между schedule и cancel: окно одновременного существования двух сигналов всё ещё возможно. До испытаний не считать устранённым и не использовать приложение как единственный будильник.

## 0.7.1 — позднее изменение системного списка (не проведено на iPhone)
- Позднее появление нового ID после первого чтения не должно превращать его в потерянный сигнал вне журнала; при изменившихся наблюдениях сохранить pending и повторить сверку.
- Позднее возвращение старого ID при удалении: не фиксировать завершение, пока отмена не подтверждена.
- Отзыв разрешения во время сверки: показывать ошибку, не подтверждать удаление. При восстановлении разрешения повторить сверку.
- Повторить все предыдущие тесты. Гонка между системным вызовом и сохранением остаётся возможной; не считать дублирование полностью устранённым.

## 0.7.2 — исполнитель восстановления (не проведено на iPhone)
- Проверить задержанное обновление системного списка: не более трёх попыток сверки до выхода с предупреждением.
- Ошибка отмены или отсутствие её подтверждения: не повторять отмену немедленно в том же вызове; сохранить журнал, проверить восстановление при новом системном обновлении.
- Отозвать разрешение между чтениями и перед отменой; проверить отсутствие ложного успеха и сохранность архива.
- Повторить все предыдущие проверки. Системные операции и запись на диск не атомарны, риск двойного сигнала при аварии остаётся.

## 0.7.3 — идемпотентность и подтверждение (не проведено на iPhone)
- Повторить одну и ту же попытку создания после ошибки schedule, если система уже создала сигнал: не создавать второй сигнал; успех только после подтверждения журнала.
- Повторить создание после выключенной промежуточной записи и смены системного UUID; логический ID сохраняется после перезапуска, повторы находят ту же запись.
- Открыть старый архив без creationID и проверить неизменённое сохранение, замену, удаление и повтор. Проверить устаревший редактор после смены системного UUID.
- Одинаковое время двух намеренно созданных разных будильников разрешено. Реальные гонки AlarmKit и восстановление после поздней доставки системных событий требуют предыдущих сценариев.

## 0.7.4 — синхронизация событий (не проведено на iPhone)
- Получить несколько системных уведомлений во время запроса разрешения или планирования; после завершённого сохранения выполняется одна дополнительная сверка, без параллельной мутации.
- При неподтверждённой отмене не повторять системный вызов немедленно из завершения операции. При новом уведомлении или возвращении приложения на передний план проверить восстановление журнала.
- При первом запуске и ошибке чтения системного списка отображается предупреждение до успешной сверки. Проверить отмену, закрытие приложения и повторный запуск; очередь в памяти не заменяет сохранённый журнал.

## 0.7.5 — целостность архива (не проведено на iPhone)
- Проверить первый запуск, миграцию, нормальную запись и восстановление pending после перезапуска.
- В тестовой сборке имитировать изменение, повреждение, удаление архива и ошибку записи; не перезаписывать неожиданные данные, не отменять сигналы после обнаруженной ошибки. Проверить блокировку и отображение предупреждения.
- Проверить доступность защищённых файлов при блокировке телефона и после перезапуска. Не считать отказ чтения первым запуском. Отдельно проверить сценарий исчезновения файла между запусками; полной защиты от такого случая пока нет.

## 0.7.6 — Dynamic Island (не проведено на iPhone)
- Обычный сигнал без отсчёта и snooze: не зависит от разрешения Live Activities; проверить звук.
- Включить отсчёт за 5 минут для разового и недельного сигнала; проверить время начала, компактный/минимальный/расширенный островок, экран блокировки и StandBy, переход в приложение без создания нового сигнала.
- Сигнал менее чем через 5 минут, переход суток и часового пояса, совместный preAlert и postAlert, повторное откладывание, отключение Live Activities до/после планирования, перезапуск, Focus, авиарежим. Проверить отсутствие нежелательной паузы и повторов, звук и точное время.
- Не включать отсчёт по умолчанию до подтверждения на устройстве; iOS управляет доступностью и отображением островка.

## Native 0.9 — обязательная проверка сборки
- Выполнить scripts/verify-ios.sh на Mac с iOS 26+ SDK. Подтвердить наличие arm64 приложения и встроенного GAlarmLiveActivity.appex, совпадение версий, требуемые Info.plist.
- Подписать оба target одной командой и проверить установку на физический iPhone. Повторить все сценарии ядра, Dynamic Island, погоды, календаря, App Intents и пресетов. Без этого релиз заблокирован.

## 0.14.0 — расширенная интеграция iOS (не проведено на устройстве)
- Добавить виджеты G Alarm и Команда G на экран Домой и экран блокировки; проверить все четыре формата, контраст и VoiceOver.
- В приложении Команды выбрать «Открыть команду G» и назначить на кнопку действия iPhone. Проверить холодный запуск, разблокировку и запуск из Siri. Микрофон не должен включаться автоматически.
- Внешние ссылки home/new/command открывают только экран, не создают сигнал. Некорректные URL и конфликтующие открытые редакторы игнорируются.
- Если сигнал пришёл при открытом редакторе, после закрытия показать экран активного сигнала. Не закрывать несохранённый редактор автоматически.
- Проверить тактильную отдачу при открытии корзины, переходе порога свайпа и остановке сигнала; переключатель отключает её. Звук и системный сигнал не зависят от тактильной отдачи.
- Проверить микрофон, локальный ИИ, отмену, уход в фон, запрет доступа и восстановление аудиосессии.

## 0.15.0 — редактор и сохранность (не проведено на устройстве)
- Сравнить новый и существующий будильник: одинаковые размеры карточек, верхних кнопок и нижнего слота; удаление видно только у существующего. Проверить 24-часовые колёса, все пресеты, отдельные дни, сигнал, snooze, замок и Dynamic Island.
- Открыть редактор существующего будильника, изменить исходную запись/системный статус, попробовать сохранить или удалить: устаревшее действие отклонено. Защищённая запись требует сохранения снятия замка перед удалением.
- После успешного создания архива удалить файл в тестовой среде, перезапустить: не загружать устаревшие UserDefaults, не создавать пустой архив, не отменять неизвестные системные сигналы. Метка не заменяет резервную копию.
- Повторить все предыдущие тесты. Подпись и тесты iPhone обязательны.

## 0.16.0 — диагностика и G Sleep (не проверено на iPhone)
- Проверить диагностику без разрешения, при повреждённом архиве, незавершённой операции, расхождениях системного списка и отключённых Live Activities. Диагностика ничего не меняет и не обещает срабатывание.
- G Sleep: ближайший сигнал, 4–12 часов планируемого сна и 0–60 минут подготовки, переход суток и часового пояса, недостаток времени и выключенные сигналы. Не менять будильники.
- Первый запрос микрофона не прерывается системным диалогом; при уходе в фон запись останавливается; слишком длинная команда не обрезается до исполняемой.

## 0.17.0 — настройки и резервное копирование (не проверено на iPhone)
- Сигнал «Мягкое пробуждение»: проверить 20 секунд, плавное изменение амплитуды, системную громкость, повторение, блокировку, Focus, авиарежим и перезапуск. Не считать громкость системного сигнала управляемой приложением.
- Изменить предпочтения звука и snooze: применяются только к новым записям в редакторе и G Core; проверить предпросмотр и подтверждение, старые записи не меняются.
- Экспорт через Файлы, импорт с предпросмотром, отмена, неверный формат, слишком большой файл, повторный импорт, конфликт ID, повреждённый архив и pending. Импорт добавляет только выключенные записи, не удаляет и не создаёт системные сигналы. Проверить работу на iPhone.

## 0.18.0 — календарь и энергопотребление (не проверено на iPhone)
- События сегодня и завтра: только после разрешения, без изменений календаря. Проверить истечение свежести, отзыв разрешения, изменение/удаление события перед подтверждением, текущие/весь день/прошедшие события, несколько встреч, переход суток и DST. Запас задаётся явно, без маршрута. Если точная дата не представима ближайшим относительным сигналом, не создавать его.
- Озвучить сводку с ближайшим будильником по расписанию, прервать при сигнале. Сверить данные при изменении календаря.
- Без выбранного города не должно быть погодного цикла; обычный интервал 5 мин, энергосбережение 15 мин, только foreground. Измерить реальный расход батареи и задержки при ручном обновлении.

## 0.19.0 — G Ecosystem (не проверено на iPhone)
- Команды «сколько будильников», «когда ложиться спать», «проверь будильники» используют версионированный локальный контракт чтения. Отказ при недоступном или устаревшем состоянии, отсутствие изменений в системном расписании. Проверить голосом, текстом и через Siri.
- Изменение настроек сигнала после календарного предложения требует повторной проверки. Сигнал и snooze отображаются до подтверждения.

## 0.20.0 — G Core, звук, защита (не проверено на iPhone)
- Уточнение черновика «а на восемь», «по выходным»: сохранить предыдущие параметры, показать полную команду и потребовать нового подтверждения. Проверить истечение 5 минут, фон, звонок, неоднозначные фразы, изменённый текст и отказ. Не редактировать уже установленный сигнал через контекст.
- Проверить побайтовое совпадение сигналов до и после оптимизации, воспроизведение и реальное время генерации/память на iPhone.
- Проверить NSFileProtection после записи архива, до первого разблокирования после перезапуска, после разблокирования, при обычной блокировке. Системное срабатывание не должно зависеть от доступа к файлу. Экспорт JSON не имеет отдельного шифрования.

## 0.20.1 — аудит кода, интерфейса и символов
- Проверить диагностику SF Symbols на iPhone; ни один символ из каталога не должен быть недоступен. Проверить виджеты, экран сигнала, главный экран, редактор, G Core, G Sleep и настройки при Dynamic Type и VoiceOver.
- Активный сигнал блокирует обычное создание/изменение/удаление, но не системную остановку/отложить. Проверить звонок во время разрешения и предпросмотра звука, прерывания аудиосессии и изменение аудиоустройства. Сохранить открытый черновик.
- Проверить запрет подтверждения старого черновика во время или после предложения ИИ, и чтение изменённого списка с прежним количеством записей.

## 0.21.0 — G Design / G Motion
- Compare main, editor, ringing screen and widget to previous approved palette and dimensions. Verify dynamic type and actual system symbols. The shared design constants keep previous native values; web and native layouts are still separate.
- Short left swipe reveals, right swipe of at least 28 points closes an open row, vertical motion does not delete. Release beyond half may delete only when unlocked. Verify gesture cancellation, haptic feedback and Reduce Motion on device.

## 0.22.0 — G Security / G Recovery
- Export AES-256-GCM JSON with newly generated 256-bit key, confirm key saved separately; import valid file, wrong key, altered ciphertext, oversize and legacy JSON. Ensure no plaintext in exported envelope and no persistent recovery key. Copy key only to local pasteboard with 120-second expiry. Verify actual Files picker, export cancellation and key handling on device.
- Initial archive read failure: retry after unlocking, missing/corrupt file remains blocked, valid file read only without rewriting or cancelling signals. A failure during a later mutation remains blocked. Never automatically replace the archive from a backup.

## 0.23.0 — G Audio / G Sleep / G Intelligence
- Verify six original tones in preview and system alarms, including Horizon (12s) and Breeze (8s), and old archives. Existing filenames and old waveforms remain unchanged. Test actual iOS playback, lock screen and system volume. One in-memory asset cache only; matching disk assets are reused, corrupted bytes replaced atomically.
- Seven calendar days display the earliest predicted signal and number of records firing that day; one-shot only once, disabled excluded, DST and midnight checked. Hints compare explicit chosen sleep duration with available time; not health monitoring or behavioral inference. No Apple Health permissions or automatic scheduling added.

## 0.24.0 — G Calendar / G Sync
- Verify separate preparation and travel durations, manual travel estimate only, old preparation preference preserved and travel defaults to zero. Check earlier recurring alarm on target day even if a one-shot occurs today. Confirm again after event/default changes.
- Export/import G-profile JSON using Files. Check all seven settings, malformed and unsupported versions, stale preview and explicit approval; no existing alarms or system permissions modified. No cloud synchronization, cross-app execution, route or location access added.

## 0.25.0 — optimization and release gate
- Compare shared projection with the day-by-day reference across DST, one-shot, weekly repeats, disabled records and equal timestamps. G Sleep uses a single minute timeline for its plan and weekly view.
- Check version/build consistency for app and widget and artifact filenames. Release 1.0 remains blocked; follow RELEASE-GATE.md. Physical device QA and signing are not completed.

## 0.25.1 — transaction boundary stabilization
- Calendar changes while an AlarmKit permission prompt is visible: re-read events and profile before dispatch. Invalidated proposals must not create even a disabled phantom record before dispatch. Prepare tone and verify availability before writing pending journal; if system scheduling is attempted, preserve existing recovery semantics.
- When a pending replacement rings before reconciliation, show its exact system ID for explicit stop/snooze; do not expose unknown IDs. Automatic journal cancellation must reject an alerting target. Test concurrent system updates, reboot and permission changes on iPhone. The OS may still change state between observations and calls; these checks are not an atomic AlarmKit transaction.

## 0.25.2 — fault and stress testing
- Reject system UUID collisions with another record's logical key and a pre-existing OS alarm before dispatch. Invalid archives remain untouched. Local journal reads bounded to 8 MiB; oversized files block edits rather than being erased. Validate pre-existing archives on device.
- Deterministic stress tests simulate stable and changing ID observations, authorization/cancel/read failures, repeated save requests, queued refreshes, disk corruption and archive size limits. Simulation is not real AlarmKit or physical crash/thermal QA.

## 0.25.3 — privacy, network and power preflight
- Verify weather requests use ephemeral sessions, no cookies/credential store/cache, exact HTTPS endpoint, no redirects and 128 KiB response ceiling. Manual city queries are bounded; geocoder Apple receives typed city, approximate coordinates go to Open-Meteo. Forget city while loading, background during geocoding/streaming, switch cities and return foreground: old responses must not update state. Verify cancellation and real energy measurements on iPhone.
- Microphone may not start after permission returns while app is inactive. Recovery key obscured when inactive, cleared on background except in-progress export; copy remains local with expiry. App switcher privacy protection requires visual device QA; no claim of secure memory erasure.
- Build preflight rejects unexpected location permissions, insecure transport exceptions and background modes; inspect final Info.plist on macOS. Privacy manifest and distribution compliance remain a release review item.

## 0.25.4 — cross-target and build compatibility
- Open all three widget routes and Siri/AppIntent command while editor, settings, command sheet or ringing screen is open. The existing screen must never be replaced; an incoming blocked command requires a new invocation. No automatic microphone or schedule change.
- Build the source ZIP on macOS, validate app/widget bundle versions against project.yml, verify the revision and SHA-256; archive build-evidence.txt. Run macOS CryptoKit tests as well as the Linux suite. No signed IPA is produced by source CI.

## 0.25.5 — audit 2.0
- Reject oversized/multiline raw commands before normalization; explicit one-shot refinement must override daily/weekly recurrence. Confirm unchanged command and defaults after permission and before dispatch, recheck first signal immediately before journal write.
- Clamp sleep duration before integer conversion. Reject non-finite wake times. Keep encrypted JSON envelope bounded without redundant slash escaping. No layout or approved colors changed. Native device QA remains mandatory.

## G Security & Recovery 2.0 — extended backup (pending physical QA)
- Export/import the old v1 JSON and encrypted backups unchanged; ordinary exports still use v1. Larger valid settled archives use explicitly marked compact v2 payloads inside the same authenticated AES-256-GCM envelope. An older app is not expected to open new v2 files. No record truncation. Verify long Unicode labels and more than 250 records.
- Read imported file to EOF with bounded chunks, reject oversize, malformed and interrupted reads. Check Files providers on iPhone. Restore with fresh IDs, disabled, never overwrite existing records. Reject a merged archive exceeding 8 MiB before persistence; users must retain the backup and free capacity first. No archive-format or scheduling changes. Real memory/latency and Files picker QA remain required.

## Guardian 2.0 — pending device QA
- Open diagnostics and command read results; wait 5 seconds, change alarm state, switch to Settings to revoke permission and return, change device time, go inactive/background. Prior green result must be hidden; recheck remains read-only. Verify no background diagnostics or repeated archive polling. Confirm history is bounded, deduplicated and cleared on process restart. Permission changes with no delivered event may remain undetected until expiration/recheck; diagnostics are not proof of actual sound playback.

## Performance 2.0 — pending device QA
- Verify initial selection from no city, changing/forgetting city, manual refresh spam, first forecast failure, retries after 15/30/60 minutes, recovery and low-power interval. During alarm mutation/response, ringing, archive lock or inactive/background state, optional weather requests must be refused/cancelled, with no stale response publication. Repeat foreground transitions while a request is in flight. No city means no automatic loop. Verify manual refresh can recover after 30 seconds without disabling automatic backoff. Measure real battery/memory; synthetic admission timings are not device measurements. Existing calendar/voice, recovery and system alarm semantics remain unchanged.

## G Stress Engine — host-only fault injection
- Critical CI additionally runs scripts/stress-process.py on Linux and macOS. Compiles unchanged production JournalDisk and JournalRecovery with a test-only executable, isolated temporary files and bounded subprocess timeouts. 64 independent writer attempts, 8 confirmed lock-holder kills, 16 atomic-write races with observed old/new and kill counts, 8 confirmed kills after durable mock cancellation. Verify pending journal survives and restart never cancels unknown or previously cancelled IDs. These are real host process kills, not actual iPhone/AlarmKit or power-loss tests; race timing does not identify a particular interrupted syscall. No production source or scheduling changes.
- Swift stress tests add every truncated prefix of a synthetic compact backup, every single-byte ciphertext/nonce/tag alteration on CryptoKit hosts and 512 integrated Guardian/Performance/restore observations. Existing tests remain mandatory. No real user data, paid service or device QA evidence is used. Physical archive protection and OS lifecycle still require iPhone tests.

## G Time Engine — pending device QA
- Calendar projection uses bounded supported civil dates, actual consecutive civil-day intervals and existing Foundation .nextTime/.first matching policy. No changes to AlarmKit recurrence, archive format or alarm cancellation. Test local and non-Gregorian calendar settings, travel across zones, manual clock changes, leap days, 23/25-hour days, Lord Howe half-hour transitions and skipped civil dates. Foundation matching behavior may differ across platforms at DST gaps/overlaps; verify actual delivery with AlarmKit, do not claim the estimate is proof of playback. Verify calendar suggestions use elapsed preparation minutes and never confirm a wrong-day one-shot. Invalid/nonfinite observations do not produce a plan or full available sleep. No visual changes.
 
## G Simulator — native UI audit (not physical QA)
- New GAlarmSimulator scheme and independent required CI job for native changes, using installed iOS 26+ iPhone runtime on the standard public Intel runner. No runtime download, paid runner, physical device, real user account or AlarmKit mock. Failure to locate/boot the runtime or run the tests fails the job.
- Tests use actual app, JournalDisk and settings. Create only disabled synthetic alarm, choose weekdays, rename, save protection, terminate/relaunch, verify persisted name/recurrence/disabled/protection, unlock and save separately, delete and verify deletion after restart. Check diagnostics expiration, sleep/command screens, settings persistence. No confirmation of an enabled alarm, calendar/microphone permission, external AI or weather request.
- Two UI passes (three for critical changes); uninstall target app between passes, preserve actual XCTest result bundles, logs and screenshot attachments on public CI for one day. Only synthetic data. Screenshot originals are evidence, not proof of actual sound or visual review. Accessibility identifiers do not change visual design; actual VoiceOver, Dynamic Type and physical iPhone tests remain separate. Existing Linux/macOS unit, stress, browser classification and unsigned device build gates are unchanged. No native auto-update or release approval.

### Simulator follow-up: switch interaction and failure evidence
CI 48466323667 (iPhone 17 Pro, iOS 26.5) ran two native UI tests, both failed when a single XCUI switch tap did not change its accessibility value (deletion protection and haptics). Seven actual screenshots were captured before failure; no completed UI pass. The underlying production cause is not established. The test now taps the trailing switch control for wide labeled rows and observes the expected value with a bounded wait, preserving all prior assertions and adding verification of unlocking. No production changes or assertion bypass. Export attachments even on failed XCTest runs, then propagate the original nonzero exit; successful runs still require both test cases and at least ten PNG attachments. Repeat all mandatory critical checks; a successful device build is not sufficient to close Simulator.

### Simulator follow-up: active editor viewport
CI 48469851985: 1/2 UI cases passed. Haptics toggled, persisted across restart and restored; editor protection case failed before tap at the viewport assertion. Eight actual named screenshot PNGs (1206 x 2622), iPhone 17 Pro / iOS 26.5, exported even on failure. The first scroll view is not a reliable editor viewport when a sheet overlays a scrollable home screen; partial hittability also does not establish that the intended switch coordinate is visible. Add a nonvisual editor scroll accessibility identifier, use the active viewport, scroll toward the target with a bounded attempt count, and require the coordinate to remain inside before one tap. Add immediate disabled-state check before every save, named protection screenshots and exact manifest-backed PNG validation for all twelve screenshots. No production alarm, archive, safety or layout logic changed. A subsequent successful critical CI is required; this is not physical device QA.

### Simulator follow-up: keyboard focus during rename
CI 48480898052: 1/2 UI cases passed. Protection switched to 1 after the active-viewport correction and both protection screenshot attachments were captured. The rename failed at XCTest line 73 after a 13-character deletion command left the observed value "G Simulator" and keyboard focus was lost. Haptics persistence still passed. The native test now checks the field center in the active viewport, taps the trailing area, requires keyboard appearance, and edits the differing suffix in a single keyboard sequence (full replacement when no prefix matches). It retains exact label, save, restart, protection and deletion assertions and all twelve named screenshot gates. This is a targeted test interaction correction, not proof of the underlying production cause or a physical device fix. Repeat mandatory critical CI.

## G Intelligence 2.0 — candidate tests
- G Simulator baseline 90bb93b5 / CI 48491387993 succeeded in all five jobs with three native UI passes, six successful cases and twelve named screenshots per pass. Device delivery was not tested.
- Test explicit sleep preferences, invalid values and unavailable schedule, disabled/one-shot/weekly alarms, next occurrence outside the seven civil-day window, DST, equal timestamps and stale diagnostics. No automatic changes. In Command G check local AI unavailable fallback, explicit time/repeat/identity preservation, review of unknown-language suggestions, reject invalid raw inputs, cancel on background/inactive/ringing/system revision/time changes and reject stale suggestions. No automatic confirmation or system mutation. Real model/locale support, physical playback and updated screenshots still require device verification.

### G Intelligence 2.0 follow-up
CI 48496261958 for 238d8ef4: Linux 290 and macOS 293 tests per observed full pass, all nine Intelligence cases successful; unsigned build successful; preview skipped (native-only scope); simulator was still running when follow-up prepared. Review found raw multiline/control bypass in direct edit/read normalization, no bound expiry on an already displayed AI suggestion, and inconsistent invalid-preference handling in the sleep read command. Added three regression cases for raw boundaries, exact proposal binding and shared sleep read calculation. No change to scheduling or confirmation rules. Repeat exact-candidate mandatory CI; verify actual model and user-visible review expiry on physical device. 

### Audit follow-up: voice and external command boundary
- External command inbox previously accepted tabs, Unicode line separators and other control characters rejected by GCoreRequest; now uses the same raw validation with the explicit empty-launch exception. Extended GAlarmRouteTests for these inputs.
- Starting a new voice command clears previous prepared and read-only state before requesting permissions. Failed recognition clears a possibly valid partial prefix rather than leaving it as a new command. Existing explicit prepare/confirm boundary and AlarmKit scheduling remain unchanged. Actual microphone authorization, partial recognition failure, interruption and UI state need physical iPhone QA; no physical evidence claimed.
- Audit baseline 7e38f069 CI 48497911403: Linux 293 tests per observed full pass, macOS 296 per observed full pass, 12 Intelligence cases passed, process stress and unsigned build successful; simulator still running at audit time. Retain all mandatory applicable tests for changed candidate. No release or merge approval.

### CI 48504368069 — shared widget dependency regression
Both verify and simulator failed during compilation of the Live Activity extension: GAlarmRoute.swift:10:22 cannot find GCoreRequest in scope. Linux and the macOS core module compile all core files together, so those successes could not establish extension compatibility. project.yml explicitly includes only GAlarmRoute.swift from the core in GAlarmLiveActivity. Move the exact raw command predicate into that Foundation-only shared file; GCoreRequest delegates to it, retaining its tooLong/unsupported error distinction and draft-refinement limit. Preserve the explicit empty-launch exception only at the launcher boundary. Add parity/limit regression and a standalone route typecheck to the existing build configuration preflight. No new widget dependencies, permissions, scheduling, layout or test exclusions. New SHA requires applicable core regression, unsigned build and simulator tests; do not rerun failed old SHA. Browser scope unchanged. Physical device QA remains outstanding.

## G Bridge 1.0 — candidate acceptance
Baseline 20427fe9, CI 48547645637: all four applicable jobs successful; 294 Linux and 297 macOS core tests, three simulator passes with six cases and 36 named screenshot attachments, standalone route typecheck, unsigned build and stress audits passed. Browser skipped (native scope). No signed or physical-device evidence.
Bridge tests cover exact envelope/round trip, allowed typed routes, unknown version/destination/operation/query, unexpected fields, invalid direct decoding, byte limit, malformed bytes, read parity, stale/future/changed/denied observations and 1000 invalid requests. On iPhone verify the new App Intent and shortcut are discoverable; each typed section opens the matching local read-only result; an active editor or ringing view is not replaced; no permissions, data return, persistent inbox, external schedule mutation, or automatic alarm execution; unavailable/stale data remains explicitly unavailable. Existing UI and alarm confirmation regressions remain mandatory. No change to other projects or release authorization.

### G Bridge 1.0 follow-up
CI 48732959976 / 5ddfc134: 301 Linux core tests passed, including seven GBridge tests; core-check failed at audit-icons.swift because list.bullet was absent from the source catalog. Native build and simulator skipped due to failed prerequisite. Add the catalog entry without weakening the audit. Improve the bridge by separating typed handoff and dedicated read-only UI from ordinary commands; add a regression for the 30-second admission window, invalid dates and monotonic clock reversal. Validate eight GBridge tests and existing core, independent, stress, native build and simulator coverage on the new SHA. On device verify typed shortcut selection, no editable command or mutation action in bridge sheet, expired/blocked launches not presented, stale data cleared, manual refresh and no external return. No claim of physical verification or new external authority. Browser sources unchanged.

### G Bridge simulator lifecycle — CI 48733630775 / 6ffef3f7
- Core-check (302 Linux tests, eight Bridge tests), macOS (305 tests) and unsigned build passed. Simulator failed. Log sequence: first app termination at 215.39s; XCTest explicitly exceeded its 300s per-test execution allowance at 299.69s; UI nevertheless completed unlock, save, delete and verified empty home at 330.14s; second termination attempted at 331.24s and failed after ~63s. Next test launch timed out; following XCTest runner recovery, the same navigation/settings test passed in 129.469s. This establishes watchdog overrun during active UI progression, not a proven production hang or a proven sole cause of the later lifecycle errors. Prior successful baseline 20427fe9 had first journeys of 256.849, 159.943 and 141.738s.
- Test-harness-only correction: set the long create/edit/restart/delete journey's XCTest executionTimeAllowance to 480 seconds within existing 600s cap. Keep default 300s for other cases, all existing individual action deadlines, 35-minute CI job deadline, three independent critical passes, disabled-only records, all twelve exact screenshot requirements and original result-bundle failure propagation. Explicitly require notRunning after each of the three original terminate calls and runningForeground within 15s after each launch. No retries, catch-and-ignore, simulated persistence, skipped steps or production changes. This is a bounded functional-test budget adjustment, not an app performance claim. Verify exact new SHA; existing CI schedules native checks conservatively for test/QA changes. No manual rerun of previous SHA. If lifecycle still fails, collect crash/termination diagnostics rather than repeatedly raising allowances. Physical playback and battery remain unverified.

### Isolated simulator matrix — infrastructure correction
CI 48793816978, f6214d8f: first retry pass succeeded (330.613s persistence journey, 85.952s navigation/settings, twelve named attachments). Second pass cancelled before completion. First attempt cancelled before restart. No evidence of repeat lifecycle failure; cancellation source not established. The prior 35-minute shared job combined simulator provisioning, compilation and three serial UI passes. Replace with independent fresh VM/device/build per pass, each retaining the 35-minute job deadline and exact existing XCTest limits and assertion/screenshot gates. Critical matrix: two standard macos-26 ARM64 jobs plus one macos-26-intel control; other native matrix: one of each. fail-fast false preserves independent outcomes; required aggregate simulator-gate fails unless entire matrix and core succeed. Unique pass/attempt artifacts prevent collisions and preserve failure evidence. Record actual architecture, Xcode, OS, disk and memory. No app or UI test edits, no additional runtime downloads, larger runners or billing changes. Standard ARM runner label verified in GitHub docs https://docs.github.com/en/actions/reference/runners/github-hosted-runners ; actual allocation remains to be verified (previous ARM allocation failures recorded). Full CI on changed workflow SHA required; no re-run of old CI. Physical AlarmKit and new bridge shortcut device QA remain outstanding.

### Release Control — CI 49003347731 / 96a14c38197efc77bcf5d04cff924ea9d4da59cf
Four prerequisite jobs succeeded. ARM jobs 150726106382 and 150726106431 cancelled with no executed steps and BlobNotFound logs; exact scheduler cancellation reason unavailable. Intel 150726106361: software keyboard appeared; XCTest sent nine deletes plus insertion at 90.69s; after a long accessibility wait, label remained exactly "Будильник" (line 89) rather than "G Simulator A". Persistence journey failed; read-only navigation/settings journey passed (148.038s). Aggregate gate failed as intended; four Release Control policy tests passed, then evidence gate rejected simulator status. No proven app hang or sole focus cause. Correct the ambiguous padded tap/long deletion interaction with a real user-facing focused name clear control (existing xmark symbol, appears only while editing), explicit focus binding, actual centered field tap, observed empty-draft save rejection, exact real keyboard insertion and single deletion, bounded observations and failure attachments. Preserve both original journeys, all previous persistence/restart/disabled-state assertions, screenshot requirements and action/job allowances. No mock data injection or retry-on-failure. Original idle field layout unchanged; editing affordance needs real visual/device review. Limit matrix provisioning to one independent job at a time as a conservative mitigation of ARM allocation contention; preserve both ARM jobs and Intel control, independent fresh runners, fail-fast false and existing 35-minute individual job timeout. This is a mitigation, not proof of scheduler cause or availability. New critical CI required; old SHA not rerun. No signing or distribution.

### Intel functional allocation policy
CI 49006603578 / 0c798647c12a4255b722382f400e8d63cb427e00: Intel passed both journeys (280.578s and 75.686s) and twelve named screenshots. Two ARM jobs cancelled without executing steps; two dependent gates failed. The exact allocation cancellation cause is unknown. User approved replacing unavailable ARM functional runners with three independent standard Intel jobs. Retain all test cases, screenshots, deadlines, fresh simulator isolation, serial provisioning, aggregate gate, and exact-SHA evidence checks. Record actual Intel architecture for each pass. ARM simulator compatibility remains explicitly unverified and a separate release blocker. No app or UI test change. New critical cycle is required because CI and evidence policy changed.

### CI 49013221496 — preparation cost and event synthesis
Exact SHA 64d79e7c43eea58be7dcca098756a81b86ea89c8. Five jobs successful; Intel pass 1 both journeys passed (335.207s, 116.090s), twelve required attachments. Intel pass 2: runner started 19:36:30Z; Homebrew compiled XcodeGen 2.49.0 in eleven minutes, xcodebuild test began 19:55:09Z, first journey failed in 134.084s with XCTest gesture synthesis timeout at UITests line 30 before editor open; read-only journey passed 155.416s. Cancellation at 20:11:46Z is consistent with the 35-minute job deadline, not proof of an app deadlock. Third pass cancelled; its log BlobNotFound, cause not established. Aggregate gates failed as intended. Replace repeated Homebrew source compilation with the exact same upstream 2.49.0 prebuilt universal release, verify official SHA-256 ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53, actual version, architecture and resource layout; bounded HTTPS download, no privileged install or unverified fallback. MIT license verified at tag 2.49.0; preserve upstream LICENSE and presets. Source https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.0. Use actual viewport and root-relative real touch coordinates rather than resolving the scroll element repeatedly during the gesture; fail if viewport invalid, keep all functional assertions and bounded reveal attempts. This is a targeted mitigation of the confirmed event-synthesis failure, not proof of its sole root cause. Add actual phase timing evidence for selection, boot, generation, test and export. Keep three independent Intel runners, max-parallel 1, every existing test, screenshot and timeout, no repeated test retry, no production or design change, ARM/device gates remain. Changed CI/harness requires full critical cycle on new SHA; no old SHA rerun.

### CI 49029059808 — native name editor focus correction
Exact candidate e0c155247f125a458a08094c0014d81ee40240b4: all three Intel jobs provisioned and completed, XcodeGen verified in 3–7 seconds. Pass 1 both journeys passed (284.100s and 115.215s), twelve required attachments. Passes 2 and 3 failed the second rename (expected G Simulator BX); clear action succeeded and save became disabled, XCTest tapped the empty field again, keyboard existed and typeText was dispatched, but the exact value predicate never passed. Navigation/settings passed in all three. No actual resulting text was recorded; precise UIKit/SwiftUI/XCTest cause is unproven. Replace dynamically laid-out SwiftUI name control with one native UITextField and sibling clear button, stable reserved trailing slot, native first responder kept while clearing, real editingChanged binding to the draft, no test-only path, disabled-state propagation, no changes to save authority/record persistence. Disable autocorrection/spell correction/automatic capitalization for explicit names, Done dismisses keyboard without saving. Retain existing dark palette/font/outer field styling; width reservation and editing control require visual/VoiceOver/Dynamic Type review. Test observes empty draft cannot be saved and native clear remains present but disabled, uses actual keyboard events through app to current responder without extra empty-field tap, validates exact full insertion and single deletion, then unchanged persistence/restart/lock/deletion scenarios. Record actual observed text and keyboard/control state if insertion fails. Preserve all prior assertions, three independent passes, deadlines and screenshot requirements; no retries, test data injection or release bypass. Exact new SHA requires full critical cycle. ARM simulator and physical iPhone QA remain separate unresolved gates.

### CI 49067671778 — native input ownership and save transition
Exact candidate 2f42bc01cd4210575eda53b2f69134929ce60ac9: five jobs succeeded, two simulator failures, two dependent gate failures, zero cancellations. Pass 1 initial name expected G Simulator AX but actual G, keyboard and clear present; navigation passed. Pass 2 both journeys passed (228.246s / 135.061s), twelve attachments. Pass 3 second rename and deletion of trailing character succeeded, save tap at 147.91s followed by 60s XCTest idle wait, editor did not disappear in 12s; navigation passed. No proof whether the save tap was lost, save failed, or keyboard/sheet transition stalled. Source inspection found active native input could be overwritten by a stale SwiftUI render snapshot and layout invalidated per keystroke; correct both, preserve native buffer while editing, propagate final text on end editing, avoid redundant clear-state changes. Save resigns active first responder before disabling content/dismissing; captures final valid draft exactly once, retains store save result, original-record verification, journal and failure alert; no retry or bypass. UI regression sends first actual character, observes exact prefix, sends remaining real keyboard events once, checks full value and deletion; retains all prior assertions and persistence/lock/restart checks. Save remains a real button tap and requires dismissal within original 12s; record status/alert/keyboard and failure screenshot if not. Production design unchanged, no new permissions. Three independent Intel passes and release validator unchanged. Source findings are plausible contributors, not established sole root causes. Full critical CI on new SHA; ARM/device/update gates remain.
