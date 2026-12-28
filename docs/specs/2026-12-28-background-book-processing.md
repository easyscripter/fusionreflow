# Фоновая обработка книг и уведомления в шторке (Android)

**Стек:** Android Kotlin (`android/app/src/main/kotlin/...`), Flutter (`lib/data/services`, `lib/ui/import`, `lib/ui/reader`, `lib/ui/library`, `lib/routing`, `lib/l10n`)
**Ветка:** `feat/reader-controls` *(поверх коммита `25f440b` с `PageCountQueueViewModel`)*
**Статус:** утверждена и реализована (2026-12-28)

---

## 1. Цель и мотивация

Чтение должно оставаться плавным и без ожиданий: пользователь запускает добавление книги (в том числе тяжёлого PDF), может сразу переключиться на чтение другой книги, свернуть приложение, заблокировать экран или смахнуть приложение из списка недавних — и обработка всё равно дойдёт до конца. Когда пользователь вернётся (или нажмёт на уведомление «Книга готова»), книга уже сконвертирована, добавлена в библиотеку и размечена по страницам.

## 2. Цели, не-цели и анти-цели

### Цели (в задаче)
- **Непрерывная обработка в фоне на Android:** конвертация книги (PDF / EPUB / FB2 / FB2.ZIP → CBOR + обложка + запись в БД) и последующий подсчёт страниц глав (`PageCountQueueViewModel`) продолжают работать при:
  - переключении на другую книгу или вкладку внутри приложения;
  - сворачивании приложения и блокировке экрана;
  - смахивании приложения из списка недавних (уничтожении `MainActivity`).
- **Уведомление в шторке Android:**
  - во время работы — постоянное уведомление `ForegroundService` с названием книги, текущим этапом, прогресс-баром и кнопкой **«Отменить»** (на этапе конвертации);
  - по завершении (если приложение свёрнуто или закрыто) — уведомление «Книга готова: <Название>» (тап открывает сразу читалку этой книги) или уведомление об ошибке импорта (тап открывает приложение);
  - если пользователь находится внутри приложения — финальное уведомление не показывается, постоянное просто снимается.
- **Надёжная связка «конвертация → подсчёт страниц»:** запуск подсчёта страниц переносится из виджета `LibraryScreen` в слой координации, чтобы подсчёт стартовал автоматически даже когда `LibraryScreen` не смонтирован (пользователь в читалке, свернул или смахнул приложение).
- **Аккуратная работа с разрешениями Android 13+:** запрос `POST_NOTIFICATIONS` один раз при первом импорте; отказ пользователя не блокирует ни импорт, ни работу `ForegroundService`.

### Не в задаче
- Очередь из нескольких конвертаций подряд и импорт папки (остаётся 1 конвертация за раз, как сейчас в `ImportViewModel`, но архитектура координатора и сервиса не мешает расширить это позже).
- Изменение схемы БД (Drift), формата блоков (`flow_core::model`) или API Rust-моста (`flutter_rust_bridge`).
- Поддержка iOS / Desktop (на не-Android платформах и в тестах сервис работает как безопасный no-op).
- Автоматический перезапуск прерванной конвертации после принудительного OOM-убийства процесса системой (принятый компромисс выбранного подхода).

### Анти-цели (что считается провалом)
- Двойной расход RAM (второй `FlutterEngine` или вторая загрузка ONNX-модели в памяти).
- Зависание `ForegroundService` и «вечное» уведомление в шторке после завершения, отмены или ошибки.
- Краш на Android 12–15 (`ForegroundServiceStartNotAllowedException`, `RemoteServiceException` по таймауту `dataSync`, падение при отказе в `POST_NOTIFICATIONS`).
- **Утечка памяти или расхода батареи:** зависший `FlutterEngine` после завершения работы, лишние `WakeLock`, частые пробуждения SystemUI уведомлениями или фоновые циклы/поллинг в простое.

---

## 3. Ограничения

- **Android SDK:** `minSdk = 26`, `targetSdk = flutter.targetSdkVersion` (актуальные требования Android 13/14/15).
- **Android 12+ (API 31+):** `ForegroundService` нельзя запускать из фона (`ForegroundServiceStartNotAllowedException`). Сервис должен стартовать, пока приложение на переднем плане (в момент начала импорта или подсчёта страниц), и **не перезапускаться** на стыке «конвертация → подсчёт страниц».
- **Android 14/15 (API 34/35):** обязательный `foregroundServiceType="dataSync"` в манифесте и обработка `Service.onTimeout(...)` (обязательная остановка сервиса при исчерпании системной квоты).
- **Android 13+ (API 33+):** разрешение `POST_NOTIFICATIONS` для отображения карточек в шторке.
- **Open-core граница и зависимости:** без сторонних Flutter-плагинов; вся нативная часть пишется на Kotlin рядом с `MainActivity.kt` и `DocumentChannel.kt`, без изменений в `fusionreflow-converter` и без новых пакетов в `pubspec.yaml`.
- **Архитектура Flutter (MVVM):** виджеты не общаются с `MethodChannel` напрямую; канал обёрнут в stateless `Service`, координация — в Riverpod-провайдере/ViewModel.

---

## 4. Рассмотренные подходы

| Подход | Суть | Компромиссы |
|---|---|---|
| **Вариант 1 (выбран):** общий `FlutterEngine` в `Application` + нативный `ForegroundService` на Kotlin | Один `FlutterEngine` в `FlutterEngineCache`; `MainActivity` подключается к нему и не уничтожает движок, пока идёт работа. Нативный `BookProcessingService` (`dataSync`, `stopWithTask="false"`) держит процесс живым и управляет шторкой. | Минимум RAM (один движок, одна ONNX-модель, одна БД Drift), переиспользование всего Dart/Rust-кода, мгновенная синхронизация UI, без новых зависимостей. Компромисс: при жёстком OOM-kill процесса конвертация не перезапустится сама. |
| **Вариант 2:** отдельный headless `FlutterEngine` в `WorkManager` / `flutter_foreground_task` | Второй `FlutterEngine` для фоновой работы + копирование исходного файла в кэш. | Переживает OOM-kill (с `WorkManager`), но **удваивает расход RAM** (два движка + ONNX), усложняет конкурентный доступ к SQLite/Drift и требует копировать большие PDF в кэш. |
| **Вариант 3:** чисто нативный Kotlin + Rust сервис | Конвертация без `FlutterEngine`. | Не покрывает подсчёт страниц (`flow_render` использует Flutter `TextPainter`) и требует дублировать работу с БД/обложками на Kotlin. |

**Решение пользователя:** выбран **Вариант 1**.

---

## 5. Архитектура и контракты

### 5.1. Нативный слой Android (`android/app/src/main/kotlin/app/fusionreflow/fusionreflow/`)

#### `FusionReflowApplication : Application()`
- Создаёт и кэширует единый `FlutterEngine` (идентификатор в `FlutterEngineCache`, например `"main_engine"`), запускает Dart entrypoint при первом обращении.
- Регистрирует на движке каналы, не зависящие от `Activity`:
  - `DocumentChannel`: методы `openFd` и `loadPdfModel` выполняются через `applicationContext` (не привязаны к `MainActivity`, поэтому работают даже после смахивания); `pick` делегируется текущей живой `MainActivity`.
  - `BackgroundProcessingChannel`: управление `BookProcessingService`, хранение `pendingBookId`, пересылка событий `onCancelRequested` и `onOpenBook` в Dart.
- Хранит состояние:
  - `activeActivity: MainActivity?` (привязывается в `MainActivity.onCreate`, очищается в `MainActivity.onDestroy`);
  - `isUiVisible: Boolean` (обновляется в `onStart` / `onStop` активности — определяет, показывать ли финальное уведомление);
  - `isProcessingActive: Boolean` (выставляется при `updateProgress` / сбрасывается при `finish` или `onTimeout`);
  - `pendingBookId: String?` (если приложение запущено холодным стартом по тапу на уведомление «Книга готова»).
- **Управление памятью при закрытии `MainActivity`:**
  - Если `MainActivity.onDestroy()` вызван с `isFinishing && !isChangingConfigurations`:
    - при `isProcessingActive == true` — движок **остаётся жив**;
    - при `isProcessingActive == false` — кэшированный движок уничтожается и удаляется из `FlutterEngineCache` (обычный выход без утечки памяти).
  - Когда обработка завершается (`finish` или `onTimeout`) и к этому моменту `activeActivity == null` — после отправки ответа по каналу (`Handler(Looper.getMainLooper()).post`) кэшированный движок уничтожается.

#### `MainActivity : FlutterFragmentActivity()`
- Переопределяет `provideFlutterEngine(context)` → возвращает общий движок из `FusionReflowApplication.ensureEngine()`.
- Переопределяет `shouldDestroyEngineWithHost()` → `false` (жизненным циклом движка управляет `FusionReflowApplication`).
- Регистрирует `ActivityResultContracts.OpenDocument()` (как сейчас) и `ActivityResultContracts.RequestPermission()` для `Manifest.permission.POST_NOTIFICATIONS` (API 33+).
- В `onCreate` и `onNewIntent` проверяет `Intent` на наличие `EXTRA_OPEN_BOOK_ID`:
  - если движок уже готов и запущен — передаёт `bookId` в Dart через `BackgroundProcessingChannel.onOpenBook` (или кладёт в `pendingBookId`, если Dart ещё не завершил `appStartup`);
  - очищает extra из intent, чтобы повторная навигация не сработала при пересоздании.

#### `BookProcessingService : Service()`
- Объявлен в `AndroidManifest.xml`:
  - `android:exported="false"`
  - `android:foregroundServiceType="dataSync"`
  - `android:stopWithTask="false"` (критично: сервис не убивается при смахивании из недавних)
- Два канала уведомлений (создаются при старте сервиса, `minSdk = 26`):
  - `book_processing_progress` (`IMPORTANCE_LOW`, без звука и вибрации) — для текущего прогресса;
  - `book_processing_result` (`IMPORTANCE_DEFAULT`) — для уведомлений «Книга готова» / «Ошибка импорта».
- Команды через `Intent` (`startForegroundService` / `startService`):
  - `ACTION_UPDATE` — вызывает `startForeground(PROGRESS_NOTIFICATION_ID, notification, FOREGROUND_SERVICE_TYPE_DATA_SYNC)` (на API 29+) и обновляет карточку:
    - заголовок: название книги;
    - текст: переданная из Dart локализованная строка этапа/прогресса;
    - прогресс-бар: определённый (`done / total`), если `total > 0`, иначе indeterminate;
    - кнопка «Отменить» (только если `cancellable == true`) → `PendingIntent` с `ACTION_CANCEL` в этот же сервис;
    - тап по карточке → открывает `MainActivity` (`FLAG_ACTIVITY_SINGLE_TOP | FLAG_ACTIVITY_CLEAR_TOP`).
  - `ACTION_CANCEL` — пересылает сигнал отмены в `FusionReflowApplication` → Dart (`onCancelRequested`).
  - `ACTION_STOP` — вызывает `stopForeground(STOP_FOREGROUND_REMOVE)` и `stopSelf()`.
- `onTimeout(startId, fgsType)` (API 35+): пересылает сигнал отмены/остановки в Dart, снимает foreground и вызывает `stopSelf()`.
- Финальное уведомление (`notifyResult`): постится через `NotificationManagerCompat` с уникальным ID (или по хэшу `bookId`), с `setAutoCancel(true)`:
  - успех: заголовок = «Книга готова» (локализовано), текст = название книги, тап → `MainActivity` с `EXTRA_OPEN_BOOK_ID = bookId`;
  - ошибка: заголовок = «Не удалось добавить книгу», текст = название книги / краткая причина, тап → `MainActivity`.
- Защитный `try/catch` вокруг `startForegroundService` (`ForegroundServiceStartNotAllowedException` / `SecurityException`): ошибка логируется, приложение не падает.

#### `AndroidManifest.xml`
- Разрешения:
  - `android.permission.FOREGROUND_SERVICE`
  - `android.permission.FOREGROUND_SERVICE_DATA_SYNC`
  - `android.permission.POST_NOTIFICATIONS`
- `<application android:name=".FusionReflowApplication" ...>`
- `<service android:name=".BookProcessingService" ... />`

---

### 5.2. Контракт канала (`BackgroundProcessingChannel`)

Единые константы в `BackgroundProcessingChannel.kt` и `lib/data/services/background_processing_channel.dart` (проверяются unit-тестом на совпадение, по аналогии с `document_channel_test.dart`):

- Имя канала: `"app.fusionreflow/background_processing"`
- **Dart → Android:**
  - `requestNotificationPermission()` → `Future<bool>` (на API < 33 возвращает `true`; на API 33+ запрашивает один раз, не бросает исключений).
  - `updateProgress({title, statusText, done, total, cancellable, cancelLabel})` → `Future<void>`.
  - `notifyCompleted({bookId, title, header})` → `Future<void>` (постит уведомление об успехе, только если `!isUiVisible`).
  - `notifyFailed({title, header, message})` → `Future<void>` (постит уведомление об ошибке, только если `!isUiVisible`).
  - `stop()` → `Future<void>` (останавливает `BookProcessingService` и сбрасывает `isProcessingActive`).
  - `consumePendingBookId()` → `Future<String?>` (читает и очищает `pendingBookId` при холодном старте).
  - `isPowerSaveMode()` → `Future<bool>` (проверяет `PowerManager.isPowerSaveMode`, чтобы не запускать лишний фоновый подсчёт страниц в режиме энергосбережения).
- **Android → Dart:**
  - `onCancelRequested()` — нажата кнопка «Отменить» в шторке.
  - `onOpenBook(bookId)` — нажато уведомление «Книга готова» при живом движке.

---

### 5.3. Слой Flutter / Dart

#### 1. `BackgroundProcessingService` (`lib/data/services/background_processing_service.dart`)
- Stateless-обёртка над `MethodChannel(BackgroundProcessingChannel.channel)`.
- На не-Android платформах и при `MissingPluginException` (в тестах) работает как безопасный no-op.
- Пробрасывает входящие колбэки `onCancelRequested` и `onOpenBook` через `Stream` или регистрируемые обработчики.

#### 2. Снимок метрик вёрстки (`ReaderLayoutSnapshot`)
- Простой keepAlive-провайдер (или поле в координаторе), хранящий последние известные `(Size viewport, FlowStyle style)` читалки.
- Обновляется при старте импорта (из `LibraryScreen`) и при открытии/изменении экрана в `ReaderScreen`.
- Благодаря этому `PageCountQueueViewModel.enqueue(...)` можно вызывать **независимо от того, открыт ли `LibraryScreen`**.

#### 3. Координатор фоновой обработки (`BackgroundProcessingCoordinator`, keepAlive Riverpod-провайдер)
Инициализируется при старте приложения (вместе с `appStartup` / `AppShell`):
- Подписывается на:
  - `importViewModelProvider` (состояние конвертации);
  - `pageCountQueueViewModelProvider` (состояние очереди подсчёта страниц);
  - события `BackgroundProcessingService` (`onCancelRequested`, `onOpenBook`).
- **Переход «конвертация → подсчёт страниц»:**
  - При `ImportAdded(:final bookId)`:
    - запрашивает метаданные/название книги (или берёт из `BookRepository`) и сразу ставит `bookId` в `PageCountQueueViewModel.enqueue(bookId, snapshot.viewport, snapshot.style)` — **до** остановки `ForegroundService`, чтобы сервис оставался активным непрерывно;
    - запоминает, что эта книга пришла из импорта, чтобы по завершении её подсчёта страниц вызвать `notifyCompleted(bookId, title)` (если UI в фоне);
    - вызывает `importViewModel.acknowledge()`.
  - При `ImportFailedState` (если причина != `cancelled`):
    - вызывает `notifyFailed(...)` (натив покажет только если UI в фоне).
- **Обновление шторки (с троттлингом и дедупликацией):**
  - Если идёт конвертация → отправляет `updateProgress(..., cancellable: true)` (приоритет над подсчётом страниц).
  - Иначе, если активна очередь подсчёта страниц → отправляет `updateProgress(..., cancellable: false)`.
  - Промежуточные обновления прогресса троттлятся (не чаще раза в **1 секунду**) и дедуплицируются (одинаковые `(title, statusText, done, total)` не отправляются повторно); смена этапа, старт и завершение отправляются немедленно.
  - Когда **и конвертация, и очередь подсчёта страниц пусты** → вызывает `stop()`.
- **Отмена из шторки:**
  - `onCancelRequested` → вызывает `importViewModelProvider.notifier.cancel()`.
- **Открытие книги по тапу на уведомление:**
  - При `onOpenBook(bookId)` и при `consumePendingBookId()` после готовности `appStartup`: проверяет через `BookRepository`, что книга жива, и переходит на `AppRoutes.readerOf(bookId)` через `appRouterProvider`.
- **Запрос разрешения на уведомления:**
  - `ImportViewModel.pickAndImport()` (или `AddBookSheet` перед/при старте импорта) вызывает `requestNotificationPermission()` один раз за сессию/установку — не блокируя и не прерывая импорт при отказе.
- **Упрощение `LibraryScreen`:**
  - Убираем из `LibraryScreen` вызов `pageCountQueueViewModelProvider.notifier.enqueue(...)` и `vm.acknowledge()` (этим теперь управляет координатор); в `LibraryScreen` остаются только UI-реакции (диалог ошибки, SnackBar при `pickFailed`) и передача актуального `ReaderLayoutSnapshot` при старте импорта.

#### 4. Локализация (`lib/l10n/app_ru.arb`, `lib/l10n/app_en.arb`, `values*/strings.xml`)
- В Dart (передаются в `updateProgress` / `notifyCompleted` / `notifyFailed`, чтобы язык шторки всегда совпадал с локалью приложения):
  - `notificationConverting` — «Конвертация…» / «Converting…»
  - `notificationConvertingProgress(done, total)` — «Конвертация · {done} из {total}» / «Converting · {done} of {total}»
  - `notificationPageCountProgress(done, total)` — «Подсчёт страниц · {done} из {total}» / «Counting pages · {done} of {total}»
  - `notificationCancel` — «Отменить» / «Cancel»
  - `notificationBookReady` — «Книга готова» / «Book is ready»
  - `notificationImportFailed` — «Не удалось добавить книгу» / «Couldn't add book»
- В Android `strings.xml` / `values-ru/strings.xml`:
  - названия каналов уведомлений («Обработка книг» / «Book processing», «Готовые книги» / «Ready books»).

---

## 6. Оптимизация энергопотребления (батарея)

Чтобы фоновая обработка не «съедала» заряд, закладываем конкретные ограничения в оба слоя (Android + Dart):

1. **Никаких `WakeLock` и никакого `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`:**
   - Сервис не захватывает `WakeLock` и не просит отключать оптимизацию батареи Android — стандартного `ForegroundService` (`dataSync`) достаточно для работы, а система сохраняет контроль над частотами CPU и режимами энергосбережения.
2. **Принцип «быстро доделать и уснуть» (zero idle overhead):**
   - Никаких периодических таймеров и поллинга — всё строго событийное.
   - Как только задачи завершены (или отменены/упали с ошибкой), `finally`-гарантия немедленно останавливает `BookProcessingService`.
   - Если `MainActivity` к этому моменту закрыта, кэшированный `FlutterEngine` сразу уничтожается — в фоне не остаётся ни Dart-изолята, ни Impeller/Skia-контекста, ни загруженной ONNX-модели.
3. **Минимум пробуждений SystemUI от уведомлений:**
   - Троттлинг обновлений прогресса не чаще **1 раза в секунду** + дедупликация неизменившегося текста/прогресса.
   - На постоянном уведомлении выставляется `setOnlyAlertOnce(true)` и канал `IMPORTANCE_LOW` (без звука, вибрации и подсветки экрана).
4. **Отсутствие лишнего рендера в фоне:**
   - При свёрнутом или смахнутом приложении `MainActivity` отсоединена от `FlutterEngine`, кадры не рендерятся; подсчёт страниц не планирует лишние фреймы и не тратит GPU.
5. **Учёт режима энергосбережения Android (`PowerManager.isPowerSaveMode`):**
   - Конвертация книги, которую пользователь явно запустил, выполняется всегда (пользователь её ждёт).
   - Автоматический фоновый подсчёт страниц после импорта **откладывается**, если на устройстве включён системный режим энергосбережения (Power Save Mode) — книга сразу появляется в библиотеке, а страницы посчитаются лениво при её открытии. *(Нативный метод `isPowerSaveMode()` в `BackgroundProcessingChannel`.)*

---

## 7. Решения, оставленные на усмотрение разработчика

- Точный порог троттлинга обновлений уведомления (ориентир: ~1000 мс).
- Числовые ID уведомлений (`PROGRESS_NOTIFICATION_ID`, генерация ID для финальных уведомлений).
- Формат хранения флага «разрешение на уведомления уже запрашивали» (в памяти сессии или `SharedPreferences` — системный диалог Android и так не показывается повторно после второго отказа).
- Детали реализации моков/фейков в тестах.

---

## 8. План тестирования (TDD и QA на устройстве)

### Автоматические тесты
- `background_processing_channel_test`: сверка всех констант между `BackgroundProcessingChannel.kt` и `background_processing_channel.dart`.
- `background_processing_coordinator_test`:
  - старт импорта → `updateProgress(cancellable: true)`;
  - завершение импорта → автоматический `enqueue` в `PageCountQueueViewModel` без остановки сервиса (`stop()` не вызывается между этапами) → `updateProgress(cancellable: false)`;
  - завершение подсчёта страниц → `notifyCompleted(bookId, title)` + `stop()`;
  - отмена через `onCancelRequested` → `importViewModel.cancel()` → `stop()` без `notifyFailed`;
  - ошибка импорта → `notifyFailed` + `stop()`;
  - троттлинг частых `ImportProgress` (не чаще 1 раза в секунду + дедупликация, смена этапа уходит сразу);
  - при `isPowerSaveMode() == true` после импорта фоновый подсчёт страниц пропускается, а `notifyCompleted` и `stop()` вызываются сразу;
  - `onOpenBook` / `consumePendingBookId` → переход в `AppRoutes.readerOf(bookId)` (и игнор, если книга удалена).
- `library_screen_test`: убедиться, что диалог ошибки и SnackBar продолжают работать, а `LibraryScreen` передаёт `ReaderLayoutSnapshot`.

### Ручная проверка на Android-устройстве (Pixel / Android 13–15)
1. **Сворачивание и блокировка экрана:** запустить импорт тяжёлого PDF → свернуть приложение и заблокировать экран → убедиться, что прогресс в шторке двигается через конвертацию и подсчёт страниц, а по завершении приходит «Книга готова».
2. **Смахивание из недавних:** запустить импорт → смахнуть приложение из Recents → убедиться, что уведомление остаётся, обработка доходит до конца, появляется «Книга готова»; тап по уведомлению открывает книгу сразу в читалке с точными номерами страниц.
3. **Чтение во время обработки:** запустить импорт → сразу открыть другую книгу и листать её → убедиться, что листание плавное, а после завершения новая книга уже с посчитанными страницами.
4. **Отмена из шторки:** запустить импорт → свернуть → нажать «Отменить» в шторке → уведомление исчезает, книга не добавляется.
5. **Отказ в разрешении на уведомления (Android 13+):** отклонить `POST_NOTIFICATIONS` → импорт всё равно проходит в фоне без крашей.
6. **Обычное закрытие без задач:** закрыть приложение, когда ничего не обрабатывается → убедиться, что сервис не запущен и уведомления нет.
