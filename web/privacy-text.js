/* privacy-text.js — the text of the privacy page (issue #408), in Polish and English,
 * and what the client keeps in the browser. Pure data: web/privacy.js renders it, and
 * test/web/privacy.test.mjs checks that STORAGE_KEYS and COOKIE list exactly the
 * localStorage keys and the cookie the client uses (so the page matches the code).
 *
 * The page describes only what the software does. Who runs the site and how to reach
 * them come from the server (Config.operator, from --operator-file), never from here:
 * the repository is public.
 * Storing one's own games is a feature of the account, on by default and possible to
 * turn off; it is never called a consent (product brief D54, #409). */

/** The cookie the server sets for a login (HttpOnly: the page never reads it). */
export const COOKIE = "ps_session";

/** Every localStorage key the client writes, with what it holds. A key ending in "." is a
 * prefix: one key per game, the game's id after the dot. */
export const STORAGE_KEYS = [
  { key: "paper-soccer.browserId", what: "browserId" },
  { key: "paper-soccer.pvp.", what: "seat" },
  { key: "paper-soccer.lang", what: "lang" },
  { key: "paper-soccer.theme", what: "theme" },
  { key: "paper-soccer.nickname", what: "nickname" },
  { key: "paper-soccer.setup", what: "setup" },
  { key: "paper-soccer.replay-unit", what: "replayUnit" },
  { key: "paper-soccer.adminToken", what: "adminToken" },
  { key: "paper-soccer.save-pending", what: "savePending" },
  { key: "paper-soccer.tournament-game.", what: "tournamentGame" },
  { key: "paper-soccer.tournament-return", what: "tournamentReturn" }
];

export const PRIVACY = {
  pl: {
    title: "Prywatność — Piłkarzyki na kartce",
    heading: "Prywatność",
    back: "← Do gry",
    langLabel: "Język", themeLabel: "Motyw", light: "jasny", night: "noc",
    intro: "Ta strona mówi, co ta strona zapisuje, po co, jak długo i kogo pytać. Opisuje to, co robi jej oprogramowanie.",
    whoH: "Kto prowadzi stronę",
    who: (name, contact) => "Stronę prowadzi " + name + ". Kontakt: " + contact + ".",
    noContact: "Prowadzący stronę nie podał swojej nazwy ani kontaktu.",
    whatH: "Co zapisujemy i po co",
    gameH: "Każda rozpoczęta gra",
    game: [
      "Ruchy, czas rozpoczęcia i ostatniego ruchu, wynik, rozmiar boiska oraz poziom bota albo pseudonimy obu osób w grze z drugą osobą.",
      "Anonimowy identyfikator przeglądarki: losowy ciąg znaków, który przeglądarka wysyła przy rozpoczęciu gry. Nie mówi, kim jesteś; pozwala tylko policzyć, z ilu przeglądarek ktoś grał.",
      "Po co: żeby gra działała, żeby można ją było obejrzeć ruch po ruchu, i do statystyk strony, które widzi tylko prowadzący.",
      "Gra treningowa nie trafia do zapisanych gier: serwer trzyma ją tylko w pamięci, dopóki trwa."
    ],
    accountH: "Konto",
    account: [
      "Nazwa użytkownika i data założenia konta.",
      "Zaszyfrowany klucz do kodów z aplikacji uwierzytelniającej.",
      "Logowania: kiedy każde się zaczęło i kiedy była ostatnia wizyta (bez adresu IP i bez opisu urządzenia).",
      "Wybór „Chcę zapisywać swoje gry do późniejszego przeglądu” i liczba otwarć gier w „Moich grach”.",
      "Grę rozegraną bez logowania zapisujemy na koncie tylko wtedy, gdy o to poprosisz zaraz po jej końcu, logując się albo zakładając konto przy jej analizie; zapisujemy wtedy też, kiedy to zrobiłeś(-aś).",
      "Zapisywanie własnych gier to funkcja konta: nowe konto ma ją włączoną, a wyłączysz ją w każdej chwili na ekranie konta. Wtedy kolejne gry nie trafiają do „Moich gier”; zapisane zostają, dopóki konto istnieje.",
      "Po co: żeby można się było zalogować i wrócić do swoich gier.",
      "Prośba o usunięcie konta (formularz niżej): przy koncie zapisujemy datę prośby, dopóki prowadzący jej nie rozpatrzy albo użycie konta jej nie anuluje, a po anulowaniu lub odrzuceniu datę zamknięcia: nową prośbę przyjmujemy dopiero 30 dni później, żeby nikt nie ponawiał jej bez końca. Po anulowaniu zapisujemy też, że trzeba cię o tym raz powiadomić.",
      "Żeby ograniczyć spam w tym formularzu, serwer liczy prośby z każdego adresu sieciowego: trzyma adres tylko w pamięci, jako skrót, przez 24 godziny. Nie trafia on na dysk ani do dzienników."
    ],
    tourH: "Turniej",
    tour: [
      "Przy każdym turnieju: konto osoby, która go utworzyła, i konta uczestników (z datą założenia konta), imiona wybrane do turnieju, ustawienia, mecze i ich wyniki.",
      "Po co: żeby turniej mógł się odbyć i żeby każdy, kto ma jego link, widział tabelę, mecze i imiona uczestników. Nazw użytkowników nikt tam nie widzi.",
      "Gry turnieju zapisujemy jak inne gry, z oznaczeniem turnieju."
    ],
    accountsOff: "Ten serwer nie ma teraz kont, więc nie zapisuje nic o kontach.",
    browserH: "W twojej przeglądarce",
    browserIntro: "Strona zapisuje w przeglądarce (ciasteczko, localStorage i sessionStorage):",
    cookie: "(ciasteczko) logowanie na tym urządzeniu; strona nie może go odczytać, wysyła je tylko przeglądarka;",
    keys: {
      browserId: "anonimowy identyfikator przeglądarki;",
      seat: "klucz miejsca w każdej grze z drugą osobą (jeden na grę), żeby można było grać dalej po odświeżeniu strony;",
      lang: "wybrany język;",
      theme: "wybrany motyw;",
      nickname: "ostatnio wpisany pseudonim;",
      setup: "ostatnie ustawienia gry z botem;",
      replayUnit: "czy powtórka idzie ruchami, czy podaniami;",
      adminToken: "tylko w przeglądarce prowadzącego: jego token administratora;",
      savePending: "(w sessionStorage, do zamknięcia karty) gra, którą chcesz zachować, gdy logujesz się albo zakładasz konto zaraz po niej.",
      tournamentGame: "(w sessionStorage, do zamknięcia karty) turniej i mecz każdej gry otwartej z turnieju (jeden na grę), żeby po niej wrócić do turnieju;",
      tournamentReturn: "(w sessionStorage, do zamknięcia karty) turniej, do którego wracasz po zalogowaniu albo założeniu konta."
    },
    browserNote: "Usuniesz je, czyszcząc dane tej strony w przeglądarce.",
    notH: "Czego nie ma",
    not: [
      "Nie ma hasła.",
      "Nie prosimy o dane, które mówią, kim jesteś: imię i nazwisko, adres, telefon czy e-mail. Identyfikator przeglądarki jest losowy, a nazwa użytkownika i pseudonim służą tylko do rozróżniania graczy. Wybierasz je sam(a), więc nie wpisuj w nich swojego imienia i nazwiska, jeśli nie chcesz ich ujawniać.",
      "Nie ma reklam ani śledzenia przez inne firmy; strona nie ładuje nic z cudzych serwerów.",
      "Analiza trenera (ocena ruchów) liczy się na twoim urządzeniu, w przeglądarce, a nie na serwerze.",
      "Strona sama nie zapisuje adresów IP: ani na dysku, ani w dziennikach."
    ],
    howLongH: "Jak długo",
    howLong: [
      "Konto: dopóki go nie usuniesz.",
      "Logowanie: 30 dni od ostatniej wizyty na tym urządzeniu.",
      "Zapisane gry: trzy lata od ostatniego ruchu, potem znikają same."
    ],
    backups: (days) => "Kopie zapasowe danych: najwyżej " + days + " " + (days === 1 ? "dzień" : "dni") + "; kopia zrobiona przed usunięciem konta może je jeszcze zawierać przez ten czas.",
    noBackups: "Prowadzący stronę nie podał, jak długo trzyma kopie zapasowe danych; kopia zrobiona przed usunięciem konta może je jeszcze zawierać.",
    howLongTour: "Turniej: trzy lata od jego zakończenia, potem znika sam.",
    deleteH: "Usunięcie konta i twoje prawa",
    delete: [
      "Konto usuniesz na ekranie konta: „Usuń konto” i świeży kod z aplikacji. Znika konto, jego klucz i logowania na wszystkich urządzeniach, a nazwę może potem zająć ktoś inny.",
      "Zostają zapisane gry, w statystykach. Z gier zapisanych w twoich „Moich grach” znika twoja nazwa, pseudonim i identyfikator przeglądarki: w grach z drugą osobą zamiast twojego pseudonimu jest „konto usunięte”, a druga osoba nadal widzi tę grę u siebie. Gry rozegrane bez zaznaczonego zapisywania gier nie są związane z kontem, więc ich nie zmieniamy: zostają z pseudonimem, jaki wtedy był.",
      "Bez telefonu z aplikacją i bez kopii klucza poproś o usunięcie konta formularzem poniżej. Prowadzący może też zresetować konto, żebyś ustawił(a) aplikację od nowa.",
      "Z turniejów znika twoja nazwa użytkownika i imię wybrane do turnieju; wyniki zostają, podpisane „usunięte konto”. Turniej, który utworzyłeś(-aś) i który jeszcze się nie zaczął, zostaje odwołany."
    ],
    requestH: "Prośba o usunięcie konta",
    requestIntro: "Prośba niczego od razu nie usuwa. Czeka 30 dni, a każde użycie konta w tym czasie ją anuluje; potem decyduje prowadzący. Użyciem jest logowanie, ale też otwarcie gry na urządzeniu, na którym konto jest wciąż zalogowane, więc tam najpierw się wyloguj.",
    requestLabel: "Nazwa użytkownika",
    requestSend: "Wyślij prośbę",
    requestSending: "Wysyłam…",
    requestEmpty: "Wpisz nazwę użytkownika.",
    requestSent: "Jeśli takie konto istnieje, rozpatrzymy prośbę po 30 dniach. Użycie konta w tym czasie ją anuluje.",
    requestNetwork: "Nie udało się połączyć z serwerem, więc prośba nie została wysłana. Spróbuj jeszcze raz.",
    requestFailed: "Serwer nie przyjął prośby. Spróbuj później.",
    rights: "O swoje dane (co jest zapisane, kopię, poprawienie, usunięcie) pytaj prowadzącego. Możesz też złożyć skargę do organu nadzorczego; w Polsce to Prezes Urzędu Ochrony Danych Osobowych (UODO, uodo.gov.pl).",
    othersH: "Inni",
    others: "Firma, która utrzymuje serwer, i sieć przed nim mogą zapisywać adresy IP w swoich dziennikach, na swoich zasadach."
  },
  en: {
    title: "Privacy — Paper soccer",
    heading: "Privacy",
    back: "← To the game",
    langLabel: "Language", themeLabel: "Theme", light: "light", night: "night",
    intro: "This page says what this site stores, why, for how long and whom to ask. It describes what its software does.",
    whoH: "Who runs the site",
    who: (name, contact) => "The site is run by " + name + ". Contact: " + contact + ".",
    noContact: "The operator of this site has not given a name or a contact.",
    whatH: "What we store, and why",
    gameH: "Each game started",
    game: [
      "The moves, when it started and the last move, the result, the board size, and the bot's level or, in a game against a person, both nicknames.",
      "An anonymous browser id: a random string the browser sends when a game starts. It does not say who you are; it only lets the site count how many browsers played.",
      "Why: so the game works, so it can be replayed move by move, and for the site's statistics, which only the operator sees.",
      "A training game is not among the saved games: the server keeps it in memory only while it is played."
    ],
    accountH: "An account",
    account: [
      "The username and the date the account was created.",
      "The encrypted key for the codes of the authenticator app.",
      "The logins: when each one started and the last visit (no IP address, no description of the device).",
      "The choice “I want to store my games for future review” and how many times games in “My games” were opened.",
      "A game played without logging in is saved to an account only when you ask for it right after it ends, by logging in or creating an account at its analysis; we then also store when you did.",
      "Storing your own games is a feature of the account: a new account has it on, and you can turn it off at any time on the account screen. Then new games do not go into “My games”; the stored ones stay while the account exists.",
      "Why: so you can log in and come back to your games.",
      "A request to delete the account (the form below): the account keeps the request's date until the operator decides or a use of the account cancels it, and after a cancellation or a rejection the date it closed: a new request is taken only 30 days later, so nobody can keep asking. After a cancellation it also keeps that you are to be told so once.",
      "To limit spam through this form, the server counts the requests from each network address: it holds the address in memory only, as a hash, for 24 hours. It never goes to disk or into logs."
    ],
    tourH: "A tournament",
    tour: [
      "For each tournament: the account of the person who created it and the accounts of the contestants (with the date each account was created), the names chosen for the tournament, its settings, the matches and their results.",
      "Why: so the tournament can be played, and so anyone with its link sees the table, the matches and the contestants' names. Nobody sees the usernames there.",
      "The tournament's games are stored as other games are, marked with the tournament."
    ],
    accountsOff: "This server has no accounts now, so it stores nothing about accounts.",
    browserH: "In your browser",
    browserIntro: "The site stores in the browser (a cookie, localStorage and sessionStorage):",
    cookie: "(a cookie) the login on this device; the page cannot read it, only the browser sends it;",
    keys: {
      browserId: "the anonymous browser id;",
      seat: "the seat key of each game against a person (one per game), so you can play on after reloading the page;",
      lang: "the chosen language;",
      theme: "the chosen theme;",
      nickname: "the nickname typed last;",
      setup: "the last settings of a game against the bot;",
      replayUnit: "whether the replay steps by moves or by passes;",
      adminToken: "only in the operator's browser: the admin token;",
      savePending: "(in sessionStorage, until the tab is closed) the game you want to keep while you log in or create an account right after it.",
      tournamentGame: "(in sessionStorage, until the tab is closed) the tournament and match of each game opened from a tournament (one per game), to come back to the tournament after it;",
      tournamentReturn: "(in sessionStorage, until the tab is closed) the tournament you come back to after logging in or creating an account."
    },
    browserNote: "You remove them by clearing this site's data in the browser.",
    notH: "What there is not",
    not: [
      "There is no password.",
      "We do not ask for anything that says who you are: your name, address, phone number or email. The browser id is random, and the username and nickname only tell players apart. You choose them yourself, so leave your real name out if you do not want to reveal it.",
      "There is no advertising and no tracking by other companies; the site loads nothing from other servers.",
      "The trainer's analysis (grading the moves) is computed on your own device, in the browser, not on the server.",
      "The site itself does not store IP addresses: not on disk, not in logs."
    ],
    howLongH: "For how long",
    howLong: [
      "An account: until you delete it.",
      "A login: 30 days from the last visit on that device.",
      "Saved games: three years from the last move, then they are deleted automatically."
    ],
    backups: (days) => "Backups of the data: at most " + days + " " + (days === 1 ? "day" : "days") + "; a backup made before an account was deleted may still hold it for that long.",
    noBackups: "The operator has not said how long backups of the data are kept; a backup made before an account was deleted may still hold it.",
    howLongTour: "A tournament: three years after it ended, then it is deleted automatically.",
    deleteH: "Deleting the account, and your rights",
    delete: [
      "You delete the account on the account screen: “Delete the account” and a fresh code from the app. The account, its key and its logins on every device go, and someone else may then take the username.",
      "The saved games stay, in the statistics. The games stored in your “My games” lose your username, nickname and browser id: in games against a person “deleted account” shows instead of your nickname, and the other person still sees the game in theirs. Games played with storing games unticked are not linked to the account, so they are not changed: they keep the nickname they were played under.",
      "Without the phone with the app and without a copy of the key, ask for the account to be deleted with the form below. The operator can also reset the account, so you can set up the app again.",
      "Tournaments lose your username and the name you chose for them; the results stay, signed “deleted account”. A tournament you created that has not started yet is cancelled."
    ],
    requestH: "Ask for an account to be deleted",
    requestIntro: "A request deletes nothing at once. It waits 30 days, and any use of the account in that time cancels it; then the operator decides. A login is a use, and so is opening the game on a device where the account is still logged in, so log out there first.",
    requestLabel: "Username",
    requestSend: "Send the request",
    requestSending: "Sending…",
    requestEmpty: "Type a username.",
    requestSent: "If such an account exists, we will consider the request after 30 days. Using the account in that time cancels it.",
    requestNetwork: "The server could not be reached, so the request was not sent. Try again.",
    requestFailed: "The server did not take the request. Try later.",
    rights: "Ask the operator about your data (what is stored, a copy, a correction, deletion). You can also complain to a supervisory authority; in Poland it is the President of the Personal Data Protection Office (UODO, uodo.gov.pl).",
    othersH: "Others",
    others: "The company that hosts the server and the network in front of it may record IP addresses in their own logs, under their own terms."
  }
};
