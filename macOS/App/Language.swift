import Foundation

enum Language: String, CaseIterable, Identifiable {
    case en, fa
    var id: String { rawValue }
    var rtl: Bool { self == .fa }
    var name: String { rtl ? "فارسی" : "English" }

    static var preferred: Language {
        Locale.preferredLanguages.first?.hasPrefix("fa") == true ? .fa : .en
    }

    subscript(_ phrase: Phrase) -> String {
        func t(_ en: String, _ fa: String) -> String { rtl ? fa : en }
        switch phrase {
        case .thisMac: return t("This Mac", "این مک")
        case .network: return t("Network", "شبکه")
        case .folders: return t("Shared Folders", "پوشه‌های اشتراکی")
        case .guide: return t("Connect Devices", "اتصال دستگاه‌ها")
        case .monitor: return t("Activity", "فعالیت‌ها")
        case .drives: return t("Network Drives", "درایوهای شبکه")
        case .settings: return t("Settings", "تنظیمات")
        case .refresh: return t("Refresh", "بازخوانی")
        case .openApp: return t("Open PeykShare", "باز کردن PeykShare")
        case .quit: return t("Quit", "خروج")
        case .serviceOn: return t("SMB is listening", "سرویس SMB فعال است")
        case .serviceOff: return t("SMB is not listening", "سرویس SMB غیرفعال است")
        case .serviceUnknown: return t("Checking SMB", "بررسی سرویس SMB")
        case .serviceError: return t("SMB status unavailable", "وضعیت SMB نامشخص است")
        case .serviceExplain:
            return t("In System Settings, enable File Sharing and review the users allowed to connect. Use a trusted network.",
                     "در تنظیمات سیستم، File Sharing را روشن و کاربران مجاز را بررسی کنید. فقط از شبکهٔ مطمئن استفاده کنید.")
        case .serviceReady:
            return t("Review users and folder permissions in System Settings. Only share on trusted networks.",
                     "کاربران و دسترسی پوشه‌ها را در تنظیمات سیستم بررسی کنید. فقط در شبکه‌های مطمئن اشتراک‌گذاری کنید.")
        case .sharingSettings: return t("Sharing Settings…", "تنظیمات اشتراک…")
        case .choose: return t("Choose Folder…", "انتخاب پوشه…")
        case .choosePrompt: return t("Select a dedicated local folder to share.", "یک پوشهٔ محلی مخصوص اشتراک انتخاب کنید.")
        case .newShare: return t("Share a Folder", "اشتراک‌گذاری پوشه")
        case .edit: return t("Edit Access…", "ویرایش دسترسی…")
        case .review: return t("Review Access", "بررسی دسترسی")
        case .shareName: return t("Network name", "نام در شبکه")
        case .nameRule:
            return t("Use 1–80 Latin letters, digits, dots, underscores or hyphens. Start with a letter or digit and avoid a final dot.",
                     "۱ تا ۸۰ حرف انگلیسی، عدد، نقطه، زیرخط یا خط تیره مجاز است. با حرف یا عدد شروع کنید و در پایان نقطه نگذارید.")
        case .readOnly: return t("Read only", "فقط خواندن")
        case .writable: return t("Writing allowed", "نوشتن مجاز است")
        case .encrypt: return t("Require SMB 3 encryption", "الزام رمزگذاری SMB 3")
        case .encrypted: return t("Encryption required", "رمزگذاری اجباری")
        case .optional: return t("Encryption optional", "رمزگذاری اختیاری")
        case .guest: return t("Guest access", "دسترسی مهمان")
        case .noGuest: return t("No guest access", "بدون دسترسی مهمان")
        case .systemShare: return t("Managed in System Settings", "مدیریت در تنظیمات سیستم")
        case .disabled: return t("Inactive", "غیرفعال")
        case .permissionNote:
            return t("macOS will ask for administrator approval. Guests are blocked. Existing file permissions and SMB accounts determine who has access. Review them before sharing.",
                     "macOS تأیید مدیر را می‌خواهد. ورود مهمان بسته است. دسترسی به حساب‌های SMB و مجوزهای فعلی فایل‌ها بستگی دارد. پیش از اشتراک آن‌ها را بررسی کنید.")
        case .riskNote:
            return t("Devices with write permission can change or delete files. If encryption is optional, some clients may send data unencrypted.",
                     "دستگاه‌های دارای مجوز نوشتن می‌توانند فایل‌ها را تغییر دهند یا حذف کنند. در صورت اختیاری بودن رمزگذاری، انتقال بدون رمزگذاری هم ممکن است.")
        case .apply: return t("Start Sharing", "شروع اشتراک")
        case .save: return t("Save Changes", "ذخیرهٔ تغییرات")
        case .cancel: return t("Cancel", "لغو")
        case .stop: return t("Stop Sharing", "توقف اشتراک")
        case .stopNote:
            return t("Connections to this share may be interrupted. Only the share record will be removed. The folder and its files will stay on this Mac.",
                     "اتصال به این پوشه ممکن است قطع شود. فقط اشتراک حذف می‌شود و پوشه و فایل‌های آن روی مک باقی می‌مانند.")
        case .approved: return t("Waiting for macOS…", "در انتظار تأیید macOS…")
        case .noShares: return t("No shared folders", "پوشهٔ اشتراکی ندارید")
        case .howToStart: return t("Choose a folder on this Mac to make it available to your other devices.", "پوشه‌ای در این مک را انتخاب کنید تا دستگاه‌های دیگرتان به آن دسترسی داشته باشند.")
        case .openFinder: return t("Open in Finder", "باز کردن در Finder")
        case .more: return t("More options", "گزینه‌های بیشتر")
        case .connect: return t("Connect", "اتصال")
        case .folder: return t("Folder", "پوشه")
        case .host: return t("Address", "نشانی")
        case .copy: return t("Copy", "کپی")
        case .copied: return t("Copied", "کپی شد")
        case .copyURL: return t("Copy SMB Address", "کپی نشانی SMB")
        case .addressMissing: return t("No network address available. Check your connection.", "نشانی شبکه پیدا نشد. اتصال را بررسی کنید.")
        case .connectHelp: return t("On the other device", "در دستگاه دیگر")
        case .qrHelp: return t("SMB address only · No password", "فقط نشانی SMB، بدون رمز عبور")
        case .iosGuide: return t("In Files, tap Browse → ••• → Connect to Server. Enter the address above.", "در Files وارد Browse شوید. روی ••• و سپس Connect to Server بزنید و نشانی بالا را وارد کنید.")
        case .androidGuide: return t("In a file manager with SMB support, add a network location. Choose SMB and enter the server address and folder.", "در فایل‌منیجر با پشتیبانی SMB، محل شبکهٔ جدید بسازید، SMB را انتخاب کنید و نشانی سرور و پوشه را وارد کنید.")
        case .windowsGuide: return t("Paste the path into the address bar in File Explorer and press Enter.", "مسیر را در نوار نشانی File Explorer وارد کنید و Enter بزنید.")
        case .macGuide: return t("In Finder, press ⌘K. Paste the address and choose Connect.", "در Finder کلیدهای ⌘K را بزنید. نشانی را وارد و Connect را انتخاب کنید.")
        case .linuxGuide: return t("In Files, open Other Locations → Connect to Server and paste the address.", "در Files از مسیر Other Locations و سپس Connect to Server نشانی را وارد کنید.")
        case .signIn: return t("Sign in with a Mac account allowed to use SMB. If .local fails, try the LAN address.", "با حساب مجاز SMB در مک وارد شوید. اگر ‎.local کار نکرد، نشانی شبکهٔ محلی را امتحان کنید.")
        case .peers: return t("Incoming connections", "اتصال‌های ورودی")
        case .peerNote: return t("Traffic on TCP 445 across all shares on this Mac. A connection does not confirm a sign-in.", "ترافیک درگاه TCP 445 برای همهٔ اشتراک‌های این مک است. اتصال به‌تنهایی به معنی ورود موفق نیست.")
        case .noPeers: return t("No incoming SMB connections", "اتصال ورودی SMB وجود ندارد")
        case .incoming: return t("Received", "دریافت")
        case .outgoing: return t("Sent", "ارسال")
        case .recent: return t("Folder activity", "تغییرات پوشه")
        case .watch: return t("Watch changes", "پایش تغییرات")
        case .watchNote: return t("Local and remote changes appear together. The last 100 events stay in memory for up to 30 minutes while this page is open.", "تغییرات محلی و راه دور با هم نمایش داده می‌شوند. تا وقتی این صفحه باز است، ۱۰۰ رویداد آخر حداکثر ۳۰ دقیقه در حافظه می‌مانند.")
        case .waiting: return t("Waiting for changes…", "در انتظار تغییرات…")
        case .clear: return t("Clear", "پاک‌سازی")
        case .added: return t("Added", "افزوده شد")
        case .changed: return t("Changed", "تغییر کرد")
        case .removed: return t("Removed", "حذف شد")
        case .renamed: return t("Moved or renamed", "جابه‌جایی یا تغییر نام")
        case .missed: return t("Some changes were missed.", "برخی تغییرات ثبت نشدند.")
        case .newDrive: return t("Connect to a server", "اتصال به سرور")
        case .driveHelp: return t("Enter an SMB address or a Windows share path. Finder handles sign-in.", "نشانی SMB یا مسیر اشتراک ویندوز را وارد کنید. ورود به حساب در Finder انجام می‌شود.")
        case .mounted: return t("Mounted shares", "پوشه‌های متصل")
        case .noDrives: return t("No SMB drives are mounted.", "درایو SMB متصل نیست.")
        case .eject: return t("Disconnect", "قطع اتصال")
        case .ejectNote: return t("Save open files first. macOS will be asked to unmount this drive without forcing it.", "ابتدا فایل‌های باز را ذخیره کنید. از macOS خواسته می‌شود درایو را بدون اجبار جدا کند.")
        case .language: return t("Language", "زبان")
        case .theme: return t("Appearance", "ظاهر")
        case .system: return t("System", "سیستم")
        case .light: return t("Light", "روشن")
        case .dark: return t("Dark", "تیره")
        case .menu: return t("Show in the menu bar", "نمایش در نوار منو")
        case .about: return t("About", "درباره")
        case .aboutNote: return t("Independent macOS port of CyClone’s CPFS. Uses macOS File Sharing. Quitting or deleting the app does not stop existing shares.", "نسخهٔ مستقل مک بر پایهٔ CPFS از CyClone، با استفاده از File Sharing مک. خروج یا حذف برنامه، اشتراک‌های قبلی را متوقف نمی‌کند.")
        case .source: return t("Source on GitHub", "کد در گیت‌هاب")
        case .license: return t("License", "مجوز")
        case .error: return t("Couldn’t complete the action", "انجام عملیات ممکن نشد")
        case .ok: return t("OK", "باشه")
        case .unsafeFolder: return t("Choose a dedicated subfolder in your home, /Users/Shared, or a local disk. Roots, links and protected folders are excluded.", "یک زیرپوشهٔ مخصوص در پوشهٔ کاربر، ‎/Users/Shared یا یک دیسک محلی انتخاب کنید. ریشهٔ دیسک، پیوندها و پوشه‌های محافظت‌شده مجاز نیستند.")
        case .unavailableFolder: return t("This local folder is unavailable. Check your permissions and try again.", "پوشه در دسترس نیست. مجوزهای دسترسی را بررسی کنید.")
        case .duplicateName: return t("This name is in use. Choose another network name.", "این نام استفاده شده است. نام دیگری انتخاب کنید.")
        case .overlap: return t("This folder overlaps an existing share. Choose a separate folder.", "این پوشه با یک اشتراک موجود هم‌پوشانی دارد. پوشهٔ جداگانه‌ای انتخاب کنید.")
        case .stale: return t("The folder or share changed. Refresh and review it again.", "پوشه یا اشتراک تغییر کرده است. فهرست را بازخوانی و دوباره بررسی کنید.")
        case .readFailure: return t("Couldn’t read the list of macOS shares. Check Sharing Settings and refresh.", "فهرست اشتراک‌های مک خوانده نشد. تنظیمات اشتراک را بررسی و فهرست را بازخوانی کنید.")
        case .verification: return t("The change could not be verified. Check Sharing Settings before trying again.", "تغییر قابل تأیید نبود. پیش از تلاش دوباره، تنظیمات اشتراک را بررسی کنید.")
        case .invalidURL: return t("Use smb://server/folder or a Windows share path without a user name or password.", "نشانی را به صورت ‎smb://server/folder یا مسیر اشتراک ویندوز، بدون نام کاربری و رمز عبور وارد کنید.")
        }
    }

    func message(_ problem: ShareProblem) -> String {
        switch problem {
        case .invalidName: return self[.nameRule]
        case .unsafeFolder: return self[.unsafeFolder]
        case .unavailableFolder: return self[.unavailableFolder]
        case .duplicateName: return self[.duplicateName]
        case .overlappingFolder: return self[.overlap]
        case .unmanaged, .changed: return self[.stale]
        case .unreadableList: return self[.readFailure]
        case .unverified: return self[.verification]
        case .cancelled: return self[.cancel]
        case .command(let details): return details
        }
    }
}

enum Phrase: CaseIterable {
    case thisMac, network, folders, guide, monitor, drives, settings, refresh, openApp, quit
    case serviceOn, serviceOff, serviceUnknown, serviceError, serviceExplain, serviceReady, sharingSettings
    case choose, choosePrompt, newShare, edit, review, shareName, nameRule, readOnly, writable, encrypt
    case encrypted, optional, guest, noGuest, systemShare, disabled, permissionNote, riskNote
    case apply, save, cancel, stop, stopNote, approved, noShares, howToStart, openFinder, more
    case connect, folder, host, copy, copied, copyURL, addressMissing, connectHelp, qrHelp
    case iosGuide, androidGuide, windowsGuide, macGuide, linuxGuide, signIn, peers, peerNote
    case noPeers, incoming, outgoing, recent, watch, watchNote, waiting, clear, added, changed, removed, renamed, missed
    case newDrive, driveHelp, mounted, noDrives, eject, ejectNote, language, theme, system, light, dark
    case menu, about, aboutNote, source, license, error, ok, unsafeFolder, unavailableFolder, duplicateName
    case overlap, stale, readFailure, verification, invalidURL
}
