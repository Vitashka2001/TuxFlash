import Foundation

/// Text of the «Інструкція» window in both languages. Kept as data next to each
/// other (rather than in Localizable.strings) so the two versions are easy to
/// keep in step paragraph by paragraph. Inline markdown (`**bold**`, `` `code` ``) is allowed.
enum GuideContent {
    enum TopicID: Hashable {
        case quickStart, controls, linux, windows, formatting, safety, troubleshooting
    }

    enum NoteKind { case tip, warning }

    enum Block {
        case heading(String)
        case text(String)
        case steps([String])
        case bullets([String])
        case terms([(term: String, meaning: String)])
        case note(NoteKind, String)
        case code(String)
    }

    struct Topic: Identifiable {
        let id: TopicID
        let symbol: String
        let title: String
        let blocks: [Block]
    }

    static func topics(english: Bool) -> [Topic] {
        english ? en : uk
    }

    // MARK: - Українська

    static let uk: [Topic] = [
        Topic(id: .quickStart, symbol: "bolt", title: "Швидкий старт", blocks: [
            .text("TuxFlash робить завантажувальну флешку з **Linux-образу** (.iso або .img) і вміє форматувати флешки. Образ записується побайтово — флешка стає точною копією образу."),
            .steps([
                "Вставте флешку. Якщо вона одна — TuxFlash обере її сам; інакше виберіть у списку **Пристрій**.",
                "У полі **Дія** залиште «Записати образ».",
                "Натисніть **Вибрати…** або просто перетягніть файл .iso / .img на вікно.",
                "За бажання вставте SHA-256 із сайту дистрибутива — TuxFlash звірить його під час запису.",
                "Натисніть **Старт**, перевірте назву флешки в діалозі й підтвердьте.",
                "Введіть пароль Mac, коли macOS попросить доступ до диска.",
                "Дочекайтеся «Готово». Флешка лишається в списку, але вже відмонтована — її можна виймати. Поле «Образ» очищається, тож можна одразу записувати наступний образ, хоч на іншу флешку.",
            ]),
            .note(.warning, "Усі дані на флешці буде знищено. Перед стартом перевірте назву й розмір пристрою в діалозі підтвердження."),
            .note(.tip, "Після запису Linux-образу macOS може сказати, що «диск не читається». Це нормально: Mac не розуміє файлову систему Linux. Натисніть «Ігнорувати» або «Вилучити»."),
        ]),
        Topic(id: .controls, symbol: "slider.horizontal.3", title: "Кнопки та поля", blocks: [
            .heading("Властивості пристрою"),
            .terms([
                ("Пристрій", "Флешка, з якою працюємо. У списку лише зовнішні знімні диски; системний диск Mac не показується ніколи. Під списком — шина, тип і розмір «як на упаковці»."),
                ("⏏ (кнопка поруч)", "Безпечно вилучити флешку, як у Finder."),
                ("Смужка зайнятості", "Що зараз на флешці: синім — зайняте файлами, світло-синім — вільне місце, сірим — розділи, які macOS не відкриває (Linux, записаний образ), порожнім — місце поза розділами. Наведіть на частину смужки, щоб побачити розділ."),
                ("Дія", "«Записати образ» — зробити завантажувальну флешку. «Форматувати» — очистити флешку для звичайних файлів."),
            ]),
            .heading("Запис образу"),
            .terms([
                ("Образ / Вибрати…", "Файл .iso або .img. Можна клацнути по полю, натиснути «Вибрати…» або перетягнути файл на вікно. Під полем — розмір, тип образу й попередження, якщо образ може не завантажитись."),
                ("SHA-256", "Контрольна сума з сайту дистрибутива. Можна вставити весь рядок із файлу SHA256SUMS — зайве відкинеться."),
                ("Порахувати", "Обчислити SHA-256 файлу зараз, не записуючи. Без цього сума все одно рахується під час запису."),
            ]),
            .heading("Форматування"),
            .terms([
                ("Схема розділів", "MBR — найсумісніший варіант (старі ПК, телевізори, магнітоли). GPT — для сучасних систем з UEFI."),
                ("Файлова система", "FAT32 читається всюди, але файл не може бути більшим за 4 ГБ. exFAT — без такого обмеження, підтримується сучасними Windows, macOS і Linux."),
                ("Мітка тому", "Назва флешки у Finder. FAT32: до 11 символів, латиниця великими літерами, цифри. exFAT: до 15 символів."),
                ("Швидке форматування", "Увімкнено — лише нова таблиця розділів і файлова система (секунди). Вимкнено — спершу вся флешка заповнюється нулями (довго, але стирає все)."),
                ("Відновити флешку", "Одна кнопка для флешки після Linux-образу: затирає старі таблиці розділів і форматує у FAT32 (MBR) з міткою «USB»."),
            ]),
            .heading("Шторки"),
            .terms([
                ("Додаткові опції (⌘K)", "Показувати великі диски (понад 256 ГБ), перевіряти запис зчитуванням, мова інтерфейсу."),
                ("Журнал (⌘L)", "Усе, що відбувається: події, помилки, а у фільтрі «Усе» — ще й команди diskutil та їх вивід. Записи можна скопіювати, зберегти у файл або очистити."),
            ]),
            .heading("Нижня панель"),
            .terms([
                ("Старт (↩)", "Почати. Неактивна, доки чогось бракує — причину видно в рядку «Статус»."),
                ("Скасувати (Esc)", "Зупинити операцію. Перерваний запис залишає флешку непридатною — потім натисніть «Відновити флешку»."),
                ("Закрити", "Вийти з програми (під час операції — лише з підтвердженням)."),
                ("Інструкція (⌘?)", "Це вікно."),
            ]),
        ]),
        Topic(id: .linux, symbol: "terminal", title: "Linux-образи", blocks: [
            .text("Майже всі сучасні дистрибутиви (Ubuntu, Fedora, Debian, Linux Mint, openSUSE, Arch, Manjaro, elementary OS тощо) випускають **hybrid ISO** — образ, який завантажується і з DVD, і з флешки після побайтового запису. Саме так їх і записує TuxFlash."),
            .heading("Як зробити правильно"),
            .steps([
                "Завантажуйте образ лише з офіційного сайту дистрибутива.",
                "Поруч з образом на сайті лежить файл **SHA256SUMS** (або сума прямо на сторінці). Скопіюйте суму у поле SHA-256.",
                "Запишіть образ. З увімкненою опцією «Перевіряти після запису» TuxFlash ще й прочитає флешку й порівняє з образом.",
                "Вставте флешку в комп'ютер і під час увімкнення натисніть клавішу меню завантаження: зазвичай **F12**, **F11**, **F10**, **F8** або **Esc** (залежить від виробника).",
                "Оберіть у меню флешку (часто з позначкою UEFI).",
            ]),
            .heading("Якщо не завантажується"),
            .bullets([
                "**Secure Boot.** Ubuntu, Fedora, Debian та openSUSE підписані й працюють із ним. Для інших дистрибутивів вимкніть Secure Boot у налаштуваннях UEFI.",
                "**UEFI чи Legacy.** Якщо флешки немає в меню, спробуйте інший режим завантаження (UEFI / CSM / Legacy) у налаштуваннях BIOS.",
                "**Mac з Intel:** вимкніть Mac, увімкніть і тримайте **⌥ Option** — з'явиться вибір дисків. На Mac з Apple Silicon (M1 і новіші) звичайні Linux-образи з флешки не завантажуються.",
                "**Попередження «образ не схожий на hybrid ISO»** означає, що це, ймовірно, образ для DVD. Пошукайте на сайті версію для USB.",
            ]),
            .note(.tip, "Образи .img (наприклад, для Raspberry Pi) — вже готовий вміст диска; вони записуються так само."),
        ]),
        Topic(id: .windows, symbol: "pc", title: "Windows-образи", blocks: [
            .text("TuxFlash **не записує** інсталятори Windows і зупиняє такі образи ще до старту. Причина технічна:"),
            .bullets([
                "ISO Windows 10/11 не є hybrid-образом: побайтово записана флешка не завантажиться.",
                "Інсталятору потрібна флешка з файлами, а головний файл **sources/install.wim** у нових версіях більший за 4 ГБ — він не вміщається у FAT32, а NTFS macOS записувати не вміє.",
            ]),
            .heading("Що робити замість цього"),
            .terms([
                ("Найпростіше — на комп'ютері з Windows", "Скористайтеся офіційною утилітою Microsoft **Media Creation Tool** («Засіб створення носія»): вона сама завантажить Windows і підготує флешку."),
                ("Вручну на Mac (для досвідчених)", "1) У TuxFlash відформатуйте флешку: **MBR + FAT32**, мітка, наприклад, WINUSB. 2) Відкрийте ISO подвійним кліком і скопіюйте на флешку все, крім sources/install.wim. 3) Розділіть install.wim на частини до 4 ГБ утилітою **wimlib** (встановлюється через Homebrew):"),
            ]),
            .code("rsync -av --exclude=sources/install.wim /Volumes/<образ>/ /Volumes/WINUSB/\nwimlib-imagex split /Volumes/<образ>/sources/install.wim /Volumes/WINUSB/sources/install.swm 3800"),
            .text("Інсталятор Windows сам знаходить файли install.swm, install2.swm…"),
        ]),
        Topic(id: .formatting, symbol: "externaldrive", title: "Форматування й відновлення", blocks: [
            .text("Режим **Форматувати** готує флешку для звичайних файлів. Перед записом образу форматувати флешку **не потрібно** — запис і так замінює на ній усе."),
            .heading("Що обрати"),
            .terms([
                ("Обмін файлами між комп'ютерами (Mac, Windows, Linux)", "**MBR + exFAT.** Файли будь-якого розміру, читається всіма сучасними системами."),
                ("Телевізор, магнітола, принтер, ігрова приставка, оновлення BIOS", "**MBR + FAT32**, коротка мітка латиницею (наприклад, USB). Такі пристрої часто розуміють лише FAT32. Файли — до 4 ГБ."),
                ("Великі файли (фільми, образи, архіви понад 4 ГБ)", "**exFAT** — FAT32 їх просто не прийме. Схема — MBR (сумісніше) або GPT."),
                ("Лише для Mac (Time Machine, APFS)", "TuxFlash робить тільки FAT32 і exFAT. Для APFS чи Mac OS Extended скористайтеся **Дисковою утилітою** macOS."),
            ]),
            .heading("Звичайне форматування — крок за кроком"),
            .steps([
                "Скопіюйте з флешки все потрібне — форматування знищує всі дані.",
                "Оберіть флешку в списку **Пристрій** і перевірте розмір.",
                "**Дія** → «Форматувати».",
                "Оберіть схему розділів і файлову систему (див. «Що обрати»).",
                "Введіть мітку тому. Для FAT32 — до 11 символів: латиниця, цифри, без пробілу на початку.",
                "Залиште **Швидке форматування** увімкненим (див. нижче, коли його вимикати).",
                "**Старт** → перевірте назву флешки в діалозі → «Продовжити».",
                "Дочекайтеся «Готово» — флешка з'явиться у Finder з новою міткою.",
            ]),
            .heading("Після запису Linux-образу"),
            .text("Флешка з образом має розділи Linux: macOS пише, що диск не читається, або бачить замалий обсяг. Щоб повернути її до звичайного використання:"),
            .steps([
                "Вставте флешку (на повідомлення macOS «не читається» натисніть «Ігнорувати»).",
                "**Дія** → «Форматувати».",
                "Натисніть **Відновити флешку** і підтвердьте — TuxFlash затре старі таблиці розділів і зробить FAT32 (MBR) з міткою «USB».",
                "Якщо потрібна інша файлова система чи мітка — після відновлення відформатуйте ще раз звичайним способом.",
            ]),
            .heading("Коли вимикати «Швидке форматування»"),
            .bullets([
                "**Перед тим як віддати чи продати флешку** — уся флешка буде заповнена нулями, і старі файли звичайними програмами вже не відновити.",
                "**Якщо флешка поводиться дивно** (помилки запису, файли псуються) — повне затирання перевіряє запис на весь обсяг; збій під час нього означає, що флешка несправна.",
                "Повне затирання довге: на USB 2.0 — до години й більше для 64 ГБ. Прогрес, швидкість і час, що залишився, видно в «Статусі».",
            ]),
            .note(.warning, "Через особливості флеш-пам'яті навіть повне затирання не гарантує 100 % знищення даних. Для справді секретних даних фізично знищуйте флешку."),
            .heading("Якщо форматування не вдається"),
            .bullets([
                "Спершу спробуйте **Відновити флешку** — вона затирає таблиці розділів, які могли заважати.",
                "Перевірте перемикач Lock на флешці чи SD-карті.",
                "Закрийте вікна Finder і програми, що відкривали файли з флешки.",
                "Спробуйте інший порт; подробиці помилки — у шторці «Журнал» (⌘L).",
            ]),
        ]),
        Topic(id: .safety, symbol: "lock.shield", title: "Безпека", blocks: [
            .bullets([
                "У списку лише **зовнішні** диски. Системний диск Mac і внутрішні диски не показуються й не можуть бути обрані.",
                "Диски понад 256 ГБ приховані (це зазвичай зовнішні SSD/HDD з даними). Показати їх можна в «Додаткових опціях».",
                "Перед кожним стиранням — діалог з точною назвою й розміром пристрою. Одразу перед записом TuxFlash ще раз перевіряє, що це та сама флешка.",
                "Пароль вводиться в системному вікні macOS — TuxFlash його не бачить і не зберігає.",
                "Під час запису macOS не монтує флешку, тож ніщо інше не може в неї писати.",
                "Mac не засинає, поки триває операція.",
            ]),
            .note(.warning, "Не виймайте флешку, поки не з'явиться «Готово» або повідомлення про помилку."),
        ]),
        Topic(id: .troubleshooting, symbol: "wrench.and.screwdriver", title: "Якщо щось пішло не так", blocks: [
            .terms([
                ("Флешки немає у списку", "Спробуйте інший порт або перехідник. Якщо флешка більша за 256 ГБ — увімкніть «Показувати великі диски» в «Додаткових опціях»."),
                ("«Не вдалося відмонтувати»", "Флешку використовує інша програма: закрийте вікна Finder і програми, які відкривали з неї файли, і спробуйте ще раз."),
                ("Флешка захищена від запису", "Перевірте перемикач Lock на флешці чи SD-карті."),
                ("Помилка перевірки після запису", "Записане не збігається з образом — флешка, ймовірно, несправна або підробна (з «намальованим» обсягом). Спробуйте іншу."),
                ("SHA-256 не збігається", "Образ завантажився з помилками або це інший файл. Завантажте його знову з офіційного сайту."),
                ("Дуже повільно", "Порти й флешки USB 2.0 пишуть 5–20 МБ/с. Під'єднайте флешку USB 3 до порту USB 3 напряму, без хаба."),
                ("Флешка «зіпсувалась»", "Режим «Форматувати» → «Відновити флешку»."),
            ]),
            .note(.tip, "Подробиці кожної помилки — у шторці «Журнал» (⌘L). Фільтр «Усе» показує й команди diskutil; журнал можна зберегти у файл."),
        ]),
    ]

    // MARK: - English

    static let en: [Topic] = [
        Topic(id: .quickStart, symbol: "bolt", title: "Quick start", blocks: [
            .text("TuxFlash makes a bootable USB stick from a **Linux image** (.iso or .img) and can format sticks. The image is written byte by byte, so the stick becomes an exact copy of it."),
            .steps([
                "Insert the stick. If it is the only one, TuxFlash selects it; otherwise choose it in the **Device** list.",
                "Leave **Action** set to “Write image”.",
                "Click **Choose…**, or just drop an .iso / .img file onto the window.",
                "Optionally paste the SHA-256 from the distribution's website — TuxFlash checks it while writing.",
                "Click **Start**, check the stick's name in the dialog and confirm.",
                "Enter your Mac password when macOS asks for access to the disk.",
                "Wait for “Done”. The stick stays in the list but is already unmounted, so it can be pulled out. The **Image** field is cleared, ready for the next image — on another stick too.",
            ]),
            .note(.warning, "Everything on the stick will be erased. Before starting, check the device name and size in the confirmation dialog."),
            .note(.tip, "After writing a Linux image macOS may say the disk “is not readable”. That is normal: the Mac does not understand Linux file systems. Click “Ignore” or “Eject”."),
        ]),
        Topic(id: .controls, symbol: "slider.horizontal.3", title: "Buttons and fields", blocks: [
            .heading("Device properties"),
            .terms([
                ("Device", "The stick to work with. Only external removable disks are listed; the Mac's system disk is never shown. Below the list: bus, type and the size “as printed on the package”."),
                ("⏏ (next to it)", "Safely eject the stick, as in Finder."),
                ("Usage bar", "What is on the stick now: blue is taken by files, light blue is free space, grey is partitions macOS does not open (Linux, a written image), empty is space outside any partition. Hover over a part of the bar to see the partition."),
                ("Action", "“Write image” makes a bootable stick. “Format” erases it for ordinary files."),
            ]),
            .heading("Writing an image"),
            .terms([
                ("Image / Choose…", "An .iso or .img file. Click the field, click “Choose…” or drop the file onto the window. Below it: size, image type and a warning if it may not boot."),
                ("SHA-256", "The checksum from the distribution's website. You can paste a whole line from SHA256SUMS — the rest is ignored."),
                ("Compute", "Calculate the file's SHA-256 now, without writing. It is calculated during writing anyway."),
            ]),
            .heading("Formatting"),
            .terms([
                ("Partition scheme", "MBR is the most compatible (old PCs, TVs, car stereos). GPT is for modern UEFI systems."),
                ("File system", "FAT32 is readable everywhere, but no single file may exceed 4 GB. exFAT has no such limit and works in current Windows, macOS and Linux."),
                ("Volume label", "The stick's name in Finder. FAT32: up to 11 characters, upper-case Latin letters and digits. exFAT: up to 15 characters."),
                ("Quick format", "On: only a new partition table and file system (seconds). Off: the whole stick is first filled with zeros (slow, but erases everything)."),
                ("Restore stick", "One click for a stick that held a Linux image: wipes old partition tables and formats it as FAT32 (MBR) named “USB”."),
            ]),
            .heading("Drawers"),
            .terms([
                ("Advanced options (⌘K)", "Show large disks (over 256 GB), verify by reading back, interface language."),
                ("Log (⌘L)", "Everything that happens: events, errors, and with the “Everything” filter also diskutil commands and their output. Copy, save to a file or clear."),
            ]),
            .heading("Bottom bar"),
            .terms([
                ("Start (↩)", "Begin. Disabled while something is missing — the reason is shown under “Status”."),
                ("Cancel (Esc)", "Stop the operation. An interrupted write leaves the stick unusable — use “Restore stick” afterwards."),
                ("Close", "Quit the app (during an operation only after confirmation)."),
                ("Guide (⌘?)", "This window."),
            ]),
        ]),
        Topic(id: .linux, symbol: "terminal", title: "Linux images", blocks: [
            .text("Almost all current distributions (Ubuntu, Fedora, Debian, Linux Mint, openSUSE, Arch, Manjaro, elementary OS and others) ship a **hybrid ISO** — an image that boots both from a DVD and from a USB stick written byte by byte. That is exactly how TuxFlash writes it."),
            .heading("Doing it right"),
            .steps([
                "Download the image only from the distribution's official website.",
                "Next to the image there is a **SHA256SUMS** file (or the sum on the page). Copy the sum into the SHA-256 field.",
                "Write the image. With “Verify after writing” on, TuxFlash also reads the stick back and compares it with the image.",
                "Plug the stick into the computer and press the boot menu key while it powers on: usually **F12**, **F11**, **F10**, **F8** or **Esc** (depends on the vendor).",
                "Choose the stick in the menu (often marked UEFI).",
            ]),
            .heading("If it does not boot"),
            .bullets([
                "**Secure Boot.** Ubuntu, Fedora, Debian and openSUSE are signed and work with it. For other distributions turn Secure Boot off in the UEFI settings.",
                "**UEFI or Legacy.** If the stick is missing from the menu, try the other boot mode (UEFI / CSM / Legacy) in the BIOS settings.",
                "**Intel Mac:** shut down, power on and hold **⌥ Option** to pick a disk. Macs with Apple silicon (M1 and later) cannot boot regular Linux images from a stick.",
                "**The “does not look like a hybrid ISO” warning** means it is probably a DVD-only image. Look for a USB version on the website.",
            ]),
            .note(.tip, ".img files (for example for Raspberry Pi) are ready-made disk contents; they are written the same way."),
        ]),
        Topic(id: .windows, symbol: "pc", title: "Windows images", blocks: [
            .text("TuxFlash **does not write** Windows installers and stops such images before starting. The reason is technical:"),
            .bullets([
                "Windows 10/11 ISOs are not hybrid images: a stick written byte by byte will not boot.",
                "The installer needs a stick with files, and its main file **sources/install.wim** is larger than 4 GB in recent versions — it does not fit on FAT32, and macOS cannot write NTFS.",
            ]),
            .heading("What to do instead"),
            .terms([
                ("Easiest — on a Windows PC", "Use Microsoft's official **Media Creation Tool**: it downloads Windows and prepares the stick by itself."),
                ("Manually on a Mac (advanced)", "1) In TuxFlash format the stick as **MBR + FAT32**, label e.g. WINUSB. 2) Open the ISO with a double click and copy everything except sources/install.wim to the stick. 3) Split install.wim into parts under 4 GB with **wimlib** (install it via Homebrew):"),
            ]),
            .code("rsync -av --exclude=sources/install.wim /Volumes/<image>/ /Volumes/WINUSB/\nwimlib-imagex split /Volumes/<image>/sources/install.wim /Volumes/WINUSB/sources/install.swm 3800"),
            .text("Windows Setup finds install.swm, install2.swm… by itself."),
        ]),
        Topic(id: .formatting, symbol: "externaldrive", title: "Formatting and restoring", blocks: [
            .text("**Format** mode prepares a stick for ordinary files. You do **not** need to format a stick before writing an image — writing replaces everything on it anyway."),
            .heading("What to choose"),
            .terms([
                ("Moving files between computers (Mac, Windows, Linux)", "**MBR + exFAT.** Files of any size, readable by all current systems."),
                ("TV, car stereo, printer, game console, BIOS update", "**MBR + FAT32**, a short Latin label (for example USB). Such devices often understand FAT32 only. Files up to 4 GB."),
                ("Large files (films, images, archives over 4 GB)", "**exFAT** — FAT32 will not take them. Scheme: MBR (more compatible) or GPT."),
                ("Mac only (Time Machine, APFS)", "TuxFlash makes FAT32 and exFAT only. For APFS or Mac OS Extended use macOS **Disk Utility**."),
            ]),
            .heading("Regular formatting, step by step"),
            .steps([
                "Copy anything you need off the stick — formatting destroys all data.",
                "Choose the stick in the **Device** list and check its size.",
                "**Action** → “Format”.",
                "Choose the partition scheme and file system (see “What to choose”).",
                "Enter a volume label. For FAT32: up to 11 characters — Latin letters, digits, no leading space.",
                "Leave **Quick format** on (see below for when to turn it off).",
                "**Start** → check the stick's name in the dialog → “Continue”.",
                "Wait for “Done” — the stick appears in Finder with its new label.",
            ]),
            .heading("After writing a Linux image"),
            .text("A stick with an image has Linux partitions: macOS says the disk is not readable or sees too small a size. To return it to normal use:"),
            .steps([
                "Insert the stick (click “Ignore” if macOS says it is not readable).",
                "**Action** → “Format”.",
                "Click **Restore stick** and confirm — TuxFlash wipes the old partition tables and makes FAT32 (MBR) labelled “USB”.",
                "If you need another file system or label, format it once more the regular way afterwards.",
            ]),
            .heading("When to turn off “Quick format”"),
            .bullets([
                "**Before giving away or selling the stick** — the whole stick is filled with zeros, so old files cannot be recovered with ordinary tools.",
                "**If the stick behaves oddly** (write errors, corrupted files) — a full wipe writes to the whole capacity; a failure during it means the stick is faulty.",
                "A full wipe is slow: on USB 2.0 an hour or more for 64 GB. Progress, speed and time left are shown under “Status”.",
            ]),
            .note(.warning, "Because of how flash memory works, even a full wipe does not guarantee 100% destruction of data. For truly secret data, destroy the stick physically."),
            .heading("If formatting fails"),
            .bullets([
                "Try **Restore stick** first — it wipes partition tables that may be in the way.",
                "Check the Lock switch on the stick or SD card.",
                "Close Finder windows and apps that opened files from the stick.",
                "Try another port; the error details are in the “Log” drawer (⌘L).",
            ]),
        ]),
        Topic(id: .safety, symbol: "lock.shield", title: "Safety", blocks: [
            .bullets([
                "Only **external** disks are listed. The Mac's system disk and internal disks are never shown and cannot be selected.",
                "Disks over 256 GB are hidden (usually external SSDs/HDDs with data). Show them in “Advanced options”.",
                "Every erase starts with a dialog naming the exact device and size. Right before writing TuxFlash checks again that it is the same stick.",
                "The password goes into a macOS system window — TuxFlash neither sees nor stores it.",
                "While writing, macOS does not mount the stick, so nothing else can write to it.",
                "The Mac does not sleep while an operation runs.",
            ]),
            .note(.warning, "Do not unplug the stick until “Done” or an error message appears."),
        ]),
        Topic(id: .troubleshooting, symbol: "wrench.and.screwdriver", title: "Troubleshooting", blocks: [
            .terms([
                ("The stick is not listed", "Try another port or adapter. If it is larger than 256 GB, turn on “Show large disks” in “Advanced options”."),
                ("“Could not unmount”", "Another app is using the stick: close Finder windows and apps that opened files from it and try again."),
                ("The stick is write-protected", "Check the Lock switch on the stick or SD card."),
                ("Verification after writing failed", "What was written differs from the image — the stick is probably faulty or fake (with an inflated capacity). Try another one."),
                ("SHA-256 does not match", "The image was downloaded with errors or it is a different file. Download it again from the official website."),
                ("Very slow", "USB 2.0 ports and sticks write 5–20 MB/s. Plug a USB 3 stick directly into a USB 3 port, without a hub."),
                ("The stick “broke”", "“Format” mode → “Restore stick”."),
            ]),
            .note(.tip, "Details of every error are in the “Log” drawer (⌘L). The “Everything” filter also shows diskutil commands; the log can be saved to a file."),
        ]),
    ]
}
