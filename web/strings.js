/* strings.js — UI text in Polish (default) and English.
 * Both languages must have the same keys (web/check.mjs). Polish addresses the
 * player without gender-marked past tense ("Nie masz ruchu", not "Utknąłeś").
 * Level names come from the server's config (rank and algorithm), never from ids.
 * Creator mode (catalogue bots, matches) names a bot by its catalogue id, which
 * the server sends; the catalogue's descriptions come from the server as they are. */

const seconds = (ms) => String(Math.round(ms / 100) / 10);
const plural = (n, one, few, many) => (n === 1 ? one : (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20)) ? few : many);

export const STR = {
  pl: {
    title: "Piłkarzyki na kartce", settings: "Ustawienia", theme: "Motyw", light: "jasny", night: "noc",
    language: "Język", dots: "Zaznaczaj zajęte punkty",
    subStart: "Gra z botem na kartce w kratkę",
    subGame: (bot, size) => "Ty kontra bot · " + bot + " · boisko " + size,
    subMatch: (a, b, size) => a + " kontra " + b + " · boisko " + size,
    newGameH: "Nowa gra", startIntro: "Wybierz boisko i przeciwnika. Wygrywa ten, kto wbije piłkę do bramki rywala.",
    boardSize: "Boisko", sizeLong: "dłuższe", sizeSquare: "kwadratowe, krótsza gra",
    botLevel: "Poziom bota",
    levelName: (rank) => "Poziom " + rank,
    levelShort: (rank) => "poziom " + rank,
    levelHint: (lv) => lv.algorithm === "mcts"
      ? "MCTS, " + lv.iterations + " " + plural(lv.iterations, "iteracja", "iteracje", "iteracji")
      : lv.algorithm === "search"
        ? "alfa-beta, do " + seconds(lv.timeMs) + " s na ruch" + (lv.evaluation === "goal-access" ? ", pilnuje dojść do swojej bramki" : lv.evaluation === "learned" ? ", wytrenowany w grach z samym sobą" : "")
        : "alfa-beta, głębokość " + lv.depth + (lv.evaluation === "retreat" ? ", trzyma piłkę przy swojej bramce" : ""),
    whoFirst: "Kto zaczyna", firstYou: "Ty", firstYouHint: "rysujesz niebieskim, grubą kreską",
    firstBot: "Bot", firstBotHint: "ty rysujesz czerwonym, cienką kreską",
    firstNote: "Niebieski długopis zawsze należy do tego, kto zaczyna.",
    startGame: "Zacznij grę", starting: "Zakładam kartkę…", loading: "Wczytuję ustawienia…",
    moves: "Ruchy", noMoves: "Jeszcze pusto — pierwszy ruch pojawi się tutaj.",
    resign: "Poddaj partię", again: "Zagraj jeszcze raz", change: "Zmień ustawienia", retry: "Spróbuj jeszcze raz",
    penName: ["niebieski długopis", "czerwony długopis"], penLine: ["gruba kreska", "cienka kreska"],
    you: "Ty", bot: (l) => "Bot · " + l,
    turnYou: "Twój ruch — ", turnAgain: "Odbicie — podajesz jeszcze raz, ", turnBot: "Ruch bota — ",
    startHint: "Piłka leży na środku boiska. Kółka pokazują, dokąd możesz podać.",
    botStart: "Bot zaczyna. Za chwilę narysuje pierwszy ruch.",
    botThinking: "Bot się zastanawia…",
    bounceHint: "Piłka trafiła na zajęty punkt, więc podajesz dalej.",
    lastMove: (who, n, bounces) => {
      let s = who + " zagrał " + n + " " + plural(n, "podanie", "podania", "podań");
      if (bounces) s += " i odbił się " + bounces + (bounces === 1 ? " raz" : " razy") + " — zajęty punkt oznacza kolejne podanie";
      return s + ".";
    },
    botName: "Bot",
    youPlayed: (n, bounces) => "Twój ostatni ruch: " + n + " " + plural(n, "podanie", "podania", "podań") + (bounces ? ", odbicia: " + bounces : "") + ".",
    goalTopYou: "tu strzelasz ty", goalTopBot: "tu strzela bot",
    warn: {
      "segment-used": "Tą kreską już grano — każdy odcinek tylko raz.",
      "along-side": "Nie wolno podawać wzdłuż bandy.",
      "not-neighbour": "Podajesz tylko do sąsiedniego punktu.",
      "off-board": "Ten punkt leży poza boiskiem.",
      illegal: "Tam nie można podać — wybierz jedno z kółek.",
      botTurn: "Teraz rysuje bot — poczekaj na swój ruch.",
      network: "Nie udało się połączyć z serwerem. Sprawdź połączenie i spróbuj jeszcze raz.",
      lost: "Serwer nie pamięta już tej partii (np. po restarcie). Zacznij nową grę.",
      seed: "Ziarno to liczba całkowita od 0 wzwyż (albo puste pole).",
      server: "Serwer odrzucił żądanie."
    },
    dirs: { "0,-1": "w górę", "1,-1": "w górę w prawo", "1,0": "w prawo", "1,1": "w dół w prawo", "0,1": "w dół", "-1,1": "w dół w lewo", "-1,0": "w lewo", "-1,-1": "w górę w lewo" },
    passTo: (d, goal) => "Podaj " + d + (goal ? " — do bramki" : ""),
    boardLabel: (size, n, x, y) => "Boisko " + size + ". Narysowano " + n + " " + plural(n, "podanie", "podania", "podań") + ". Piłka w kolumnie " + (x + 1) + ", rzędzie " + (y + 1) + ".",
    result: {
      goal: ["Gol!", "Wygrywasz.", "Piłka wpadła do bramki bota."],
      "bot-goal": ["Gol bota", "Przegrywasz.", "Bot wbił piłkę do twojej bramki."],
      "own-goal": ["Gol samobójczy", "Przegrywasz.", "Piłka trafiła do twojej własnej bramki."],
      "bot-own-goal": ["Samobój bota!", "Wygrywasz.", "Bot podał piłkę do własnej bramki."],
      stuck: ["Nie masz ruchu", "Przegrywasz.", "To ty nie masz już ruchu: z tego punktu nie prowadzi żadne wolne podanie."],
      "bot-stuck": ["Bot nie ma ruchu", "Wygrywasz.", "To bot nie ma już ruchu: z tego punktu nie prowadzi żadne wolne podanie."],
      resign: ["Partia poddana", "Przegrywasz.", "Poddanie partii kończy grę od razu."]
    },
    stuckWho: { human: "ty", bot: "bot" },
    facts: { board: "Boisko", level: "Bot", moves: "Ruchy", passes: "Podania", pen: "Twój długopis", stuck: "Bez ruchu", first: "Pierwszy", second: "Drugi", seed: "Ziarno", opening: "Otwarcie", seriesSeed: "Ziarno serii" },
    creatorGameH: "Gra z botem twórcy",
    creatorGameIntro: "Tryb twórcy: każdy bot z katalogu, pod swoim identyfikatorem. Wybierz go tutaj i zacznij grę przyciskiem niżej. Bot spoza listy publicznej może myśleć do minuty na ruch.",
    groupName: { public: "publiczne poziomy", classic: "klasyczne", experiment: "eksperymentalne", rejected: "odrzucone" },
    matchH: "Bot kontra bot",
    matchIntro: "Wybierz dwa boty z katalogu i boisko, a potem oglądaj mecz ruch po ruchu.",
    matchFirst: "Pierwszy — niebieski długopis", matchSecond: "Drugi — czerwony długopis",
    startMatch: "Zacznij mecz", newMatch: "Nowy mecz",
    step: "Krok", play: "Odtwarzaj", pause: "Pauza", speed: "Tempo", speedSlow: "wolno", speedNormal: "normalnie", speedFast: "szybko",
    replayH: "Powtórka", replayUnit: "Krok o", unitMove: "ruch", unitPass: "podanie",
    replayBtn: { first: "Na początek: pusta plansza", prev: "Krok wstecz", play: "Odtwarzaj powtórkę", pause: "Zatrzymaj powtórkę", next: "Krok dalej", last: "Na koniec: pozycja końcowa" },
    replayPos: (m, ms, p, ps) => "ruch " + m + " / " + ms + (ps ? " · podanie " + p + " / " + ps : ""),
    replayAt: (m, p, ps) => m === 0 ? "Przeglądasz pustą planszę, przed pierwszym ruchem."
      : p < ps ? "Przeglądasz pozycję w trakcie ruchu " + m + " (podanie " + p + " / " + ps + ")."
        : "Przeglądasz pozycję po ruchu " + m + ".",
    replayHint: "Wynik pokaże się na końcu powtórki (⏭ lub End).",
    jumpTo: (m) => "Pokaż pozycję po ruchu " + m,
    seatName: ["pierwszy", "drugi"],
    matchTurn: "Ruch: ",
    matchStart: "Mecz gotowy. „Krok” gra jeden ruch, „Odtwarzaj” gra ruch za ruchem.",
    matchThinking: (id) => id + " się zastanawia…",
    goalFor: (id) => "tu strzela " + id,
    matchResult: (kind, by, win) => kind === "goal"
      ? ["Gol!", win + " wygrywa.", "Bot " + by + " wbił piłkę do bramki rywala."]
      : kind === "own-goal"
        ? ["Gol samobójczy", win + " wygrywa.", "Bot " + by + " podał piłkę do własnej bramki."]
        : ["Bez ruchu", win + " wygrywa.", "Bot " + by + " nie ma już ruchu: z tego punktu nie prowadzi żadne wolne podanie."]
,
    /* Series (E05): best of 3 or 5. */
    seriesH: "Rozgrywka",
    seriesOne: "jedna gra", seriesOneHint: "wybierasz, kto zaczyna",
    seriesBo3: "do 2 wygranych (z 3)", seriesBo5: "do 3 wygranych (z 5)",
    seriesHint: "zaczynacie na zmianę, pierwszą grę losuje serwer",
    seriesNote: "Każda gra serii liczy się jako wygrana dla zwycięzcy, także poddana.",
    bestOf: (n) => (n === 3 ? "do 2 wygranych (z 3)" : n === 5 ? "do 3 wygranych (z 5)" : "jeden mecz"),
    seriesYou: "Ty", seriesBot: "bot",
    seriesBar: (target, game, a, sa, sb, b) => "Seria do " + target + " wygranych · gra " + game + " · " + a + " " + sa + " : " + sb + " " + b,
    seriesScore: (a, sa, sb, b) => "Wynik serii: " + a + " " + sa + " : " + sb + " " + b,
    seriesWonYou: (w, l) => "Serię wygrywasz " + w + " : " + l,
    seriesWonBot: (w, l) => "Serię wygrywa bot " + w + " : " + l,
    seriesWonBy: (id, w, l) => "Serię wygrywa " + id + " " + w + " : " + l,
    nextGame: "Następna gra", newGame: "Nowa gra", nextMatch: "Następny mecz", newSeries: "Nowa seria",
    matchSeed: "Ziarno (opcjonalnie)", seedHint: "puste — losowe",
    opening: "losowe otwarcie",
    openingDone: (n) => "Losowe otwarcie: " + n + " " + plural(n, "podanie wylosowane", "podania wylosowane", "podań wylosowanych") + " według zasad, nie przez boty.",
    openingLegend: "przerywana kreska — losowe otwarcie",
    openingFact: (n) => n + " " + plural(n, "losowe podanie", "losowe podania", "losowych podań"),
    /* Admin view (spec 2026-12-07-admin-view, C3–C5). */
    adminLink: "Admin",
    admin: {
      title: "Admin — Piłkarzyki na kartce", heading: "Widok administratora", back: "← Do gry", logout: "Wyloguj",
      noToken: "Ta przeglądarka nie ma tokenu administratora.",
      noTokenHint: "Otwórz stronę gry z dopiskiem #admin= i tokenem w adresie, żeby go tu zapisać.",
      refused: "Serwer odrzucił token.",
      noAdmin: "Ten serwer nie ma widoku administratora (uruchomiono go bez --admin-token-file).",
      loading: "Wczytuję…",
      tabList: "Lista", tabStats: "Statystyki", hideMine: "Ukryj moje gry",
      memoryOnly: "Historia nie jest zapisywana na dysku: widać tylko to, co serwer pamięta od startu.",
      filterKind: "Rodzaj", filterState: "Stan", any: "wszystkie",
      kind: { game: "gra", series: "seria", match: "mecz botów", "match-series": "seria botów" },
      state: { on: "trwa", over: "zakończona", abandoned: "porzucona" },
      col: { kind: "Rodzaj", started: "Start", lastMove: "Ostatni ruch", size: "Boisko", bots: "Poziom / boty", starter: "Zaczyna",
        state: "Stan i koniec", moves: "Ruchy", score: "Seria", admin: "Admin" },
      shown: (n, total) => "Pokazano " + n + " z " + total + ".",
      more: "Więcej", empty: "Brak wpisów.",
      player: "gracz", bot: "bot", mine: "moja",
      ending: { goal: "gol", "own-goal": "samobój", stuck: "bez ruchu", resign: "poddana" },
      wins: (who) => "wygrywa " + who,
      openEntry: (kind, when) => "Otwórz: " + kind + ", " + when,
      backToList: "← Lista",
      gamesH: "Gry serii", gameN: (n) => "Gra " + n,
      goalPlayer: "tu strzela gracz", goalBot: "tu strzela bot",
      unfinished: "To nie jest koniec: widać pozycję z chwili otwarcia, tylko do oglądania.",
      facts: { kind: "Rodzaj", id: "Id", started: "Start", lastMove: "Ostatni ruch", size: "Boisko", level: "Poziom", bots: "Boty",
        human: "Gracz gra", starter: "Zaczyna", state: "Stan", moves: "Ruchy", passes: "Podania", seed: "Ziarno", opening: "Otwarcie", admin: "Moja gra" },
      humanSeat: { first: "pierwszy, niebieskim", second: "drugi, czerwonym" },
      yes: "tak", no: "nie",
      stats: {
        generated: (when) => "Stan na " + when + ".",
        totalsH: "Razem", totals: { games: "gry z botem", series: "serie", matches: "mecze botów", matchSeries: "serie botów" },
        browsers: "przeglądarki", browsersNote: "Liczba różnych przeglądarek, nie osób.",
        byKindH: "Gry według rodzaju", byKind: { single: "pojedyncze gry", inSeries: "gry w seriach", match: "mecze botów" },
        byLevelH: "Gry według poziomu bota",
        endingsH: "Jak skończyły się gry z botem",
        endings: { humanWon: "wygrał gracz", botWon: "wygrał bot", resign: "poddane", unfinished: "trwają", abandoned: "porzucone" },
        stuckH: "Gry zakończone brakiem ruchu", stuck: { human: "utknął gracz", bot: "utknął bot" },
        stuckNote: "Te gry są już policzone wyżej jako wygrana drugiej strony.",
        abandonedNote: (m) => "Porzucona: bez ruchu od " + m + " min albo przerwana restartem serwera.",
        averageH: "Średnia długość w ruchach (zakończone)", average: { game: "gry z botem", match: "mecze botów" },
        perHourH: "Rozpoczęte w ostatnich 48 godzinach (UTC)", perDayH: "Rozpoczęte dziennie (UTC)",
        count: "Liczba", none: "—",
        barLabel: (when, n) => when + ": " + n
      }
    }
  },
  en: {
    title: "Paper Soccer", settings: "Settings", theme: "Theme", light: "light", night: "night",
    language: "Language", dots: "Mark occupied points",
    subStart: "A game against the bot on squared paper",
    subGame: (bot, size) => "You vs the bot · " + bot + " · " + size + " pitch",
    subMatch: (a, b, size) => a + " vs " + b + " · " + size + " pitch",
    newGameH: "New game", startIntro: "Pick the pitch and your opponent. Whoever puts the ball into the other goal wins.",
    boardSize: "Pitch", sizeLong: "longer", sizeSquare: "square, shorter game",
    botLevel: "Bot level",
    levelName: (rank) => "Level " + rank,
    levelShort: (rank) => "level " + rank,
    levelHint: (lv) => lv.algorithm === "mcts"
      ? "MCTS, " + lv.iterations + (lv.iterations === 1 ? " iteration" : " iterations")
      : lv.algorithm === "search"
        ? "alpha-beta, up to " + seconds(lv.timeMs) + " s per move" + (lv.evaluation === "goal-access" ? ", guards the way into its own goal" : lv.evaluation === "learned" ? ", trained by playing itself" : "")
        : "alpha-beta, depth " + lv.depth + (lv.evaluation === "retreat" ? ", keeps the ball near its own goal" : ""),
    whoFirst: "Who starts", firstYou: "You", firstYouHint: "you draw in blue, the thick line",
    firstBot: "The bot", firstBotHint: "you draw in red, the thin line",
    firstNote: "The blue pen always belongs to whoever starts.",
    startGame: "Start the game", starting: "Taping the sheet down…", loading: "Loading the settings…",
    moves: "Moves", noMoves: "Nothing yet — the first move will be written here.",
    resign: "Resign", again: "Play again", change: "Change settings", retry: "Try again",
    penName: ["blue pen", "red pen"], penLine: ["thick line", "thin line"],
    you: "You", bot: (l) => "Bot · " + l,
    turnYou: "Your move — ", turnAgain: "Bounce — pass again, ", turnBot: "Bot's move — ",
    startHint: "The ball is on the centre spot. The rings show where you can pass.",
    botStart: "The bot starts. It will draw its first move in a moment.",
    botThinking: "The bot is thinking…",
    bounceHint: "The ball landed on an occupied point, so you pass again.",
    lastMove: (who, n, bounces) => {
      let s = who + " made " + n + (n === 1 ? " pass" : " passes");
      if (bounces) s += " and bounced " + (bounces === 1 ? "once" : bounces + " times") + " — landing on an occupied point means passing again";
      return s + ".";
    },
    botName: "The bot",
    youPlayed: (n, bounces) => "You made " + n + (n === 1 ? " pass" : " passes") + (bounces ? ", bouncing " + bounces + "×" : "") + ".",
    goalTopYou: "you score here", goalTopBot: "the bot scores here",
    warn: {
      "segment-used": "That line is already drawn — each segment only once.",
      "along-side": "You can't pass along the side.",
      "not-neighbour": "You can only pass to a neighbouring point.",
      "off-board": "That point is off the pitch.",
      illegal: "You can't pass there — pick one of the rings.",
      botTurn: "The bot is drawing — wait for your move.",
      network: "Could not reach the server. Check the connection and try again.",
      lost: "The server no longer knows this game (for example after a restart). Start a new game.",
      seed: "The seed is a whole number from 0 up (or leave it empty).",
      server: "The server refused the request."
    },
    dirs: { "0,-1": "up", "1,-1": "up and right", "1,0": "right", "1,1": "down and right", "0,1": "down", "-1,1": "down and left", "-1,0": "left", "-1,-1": "up and left" },
    passTo: (d, goal) => "Pass " + d + (goal ? " — into the goal" : ""),
    boardLabel: (size, n, x, y) => size + " pitch. " + n + (n === 1 ? " pass" : " passes") + " drawn. The ball is at column " + (x + 1) + ", row " + (y + 1) + ".",
    result: {
      goal: ["Goal!", "You win.", "The ball went into the bot's goal."],
      "bot-goal": ["The bot scores", "You lose.", "The bot put the ball into your goal."],
      "own-goal": ["Own goal", "You lose.", "The ball went into your own goal."],
      "bot-own-goal": ["Bot's own goal!", "You win.", "The bot passed into its own goal."],
      stuck: ["No move left", "You lose.", "You are the one stuck: no free pass leads out of this point."],
      "bot-stuck": ["The bot is stuck", "You win.", "The bot is the one stuck: no free pass leads out of this point."],
      resign: ["You resigned", "You lose.", "Resigning ends the game at once."]
    },
    stuckWho: { human: "you", bot: "the bot" },
    facts: { board: "Pitch", level: "Bot", moves: "Moves", passes: "Passes", pen: "Your pen", stuck: "Stuck", first: "First", second: "Second", seed: "Seed", opening: "Opening", seriesSeed: "Series seed" },
    creatorGameH: "Play a creator bot",
    creatorGameIntro: "Creator mode: every bot in the catalogue, under its id. Pick one here and start with the button below. A bot outside the public list may think up to a minute per move.",
    groupName: { public: "public levels", classic: "classic", experiment: "experiments", rejected: "rejected" },
    matchH: "Bot against bot",
    matchIntro: "Pick two catalogue bots and a pitch, then watch the match move by move.",
    matchFirst: "First — blue pen", matchSecond: "Second — red pen",
    startMatch: "Start the match", newMatch: "New match",
    step: "Step", play: "Play", pause: "Pause", speed: "Speed", speedSlow: "slow", speedNormal: "normal", speedFast: "fast",
    replayH: "Replay", replayUnit: "Step by", unitMove: "move", unitPass: "pass",
    replayBtn: { first: "To the start: the empty board", prev: "Step back", play: "Play the replay", pause: "Stop the replay", next: "Step forward", last: "To the end: the final position" },
    replayPos: (m, ms, p, ps) => "move " + m + " / " + ms + (ps ? " · pass " + p + " / " + ps : ""),
    replayAt: (m, p, ps) => m === 0 ? "You are looking at the empty board, before the first move."
      : p < ps ? "You are looking at the position during move " + m + " (pass " + p + " / " + ps + ")."
        : "You are looking at the position after move " + m + ".",
    replayHint: "The result shows at the end of the replay (⏭ or End).",
    jumpTo: (m) => "Show the position after move " + m,
    seatName: ["first", "second"],
    matchTurn: "To move: ",
    matchStart: "The match is ready. “Step” plays one move, “Play” plays move after move.",
    matchThinking: (id) => id + " is thinking…",
    goalFor: (id) => id + " scores here",
    matchResult: (kind, by, win) => kind === "goal"
      ? ["Goal!", win + " wins.", "The bot " + by + " put the ball into the other goal."]
      : kind === "own-goal"
        ? ["Own goal", win + " wins.", "The bot " + by + " passed into its own goal."]
        : ["No move left", win + " wins.", "The bot " + by + " is stuck: no free pass leads out of this point."],
    seriesH: "Play",
    seriesOne: "a single game", seriesOneHint: "you choose who starts",
    seriesBo3: "first to 2 wins (best of 3)", seriesBo5: "first to 3 wins (best of 5)",
    seriesHint: "you take turns to start; the server draws who starts game 1",
    seriesNote: "Every game of a series counts as a win for its winner, a resigned one too.",
    bestOf: (n) => (n === 3 ? "first to 2 wins (best of 3)" : n === 5 ? "first to 3 wins (best of 5)" : "a single match"),
    seriesYou: "You", seriesBot: "bot",
    seriesBar: (target, game, a, sa, sb, b) => "Series to " + target + " wins · game " + game + " · " + a + " " + sa + " : " + sb + " " + b,
    seriesScore: (a, sa, sb, b) => "Series score: " + a + " " + sa + " : " + sb + " " + b,
    seriesWonYou: (w, l) => "You win the series " + w + " : " + l,
    seriesWonBot: (w, l) => "The bot wins the series " + w + " : " + l,
    seriesWonBy: (id, w, l) => id + " wins the series " + w + " : " + l,
    nextGame: "Next game", newGame: "New game", nextMatch: "Next match", newSeries: "New series",
    matchSeed: "Seed (optional)", seedHint: "empty — random",
    opening: "random opening",
    openingDone: (n) => "Random opening: " + n + (n === 1 ? " pass" : " passes") + " drawn by the rules, not by the bots.",
    openingLegend: "dashed line — random opening",
    openingFact: (n) => n + (n === 1 ? " random pass" : " random passes"),
    adminLink: "Admin",
    admin: {
      title: "Admin — Paper Soccer", heading: "Admin view", back: "← Back to the game", logout: "Log out",
      noToken: "No admin token in this browser.",
      noTokenHint: "Open the game's address with #admin= and the token after it to store it here.",
      refused: "The server refused the token.",
      noAdmin: "This server has no admin view (it was started without --admin-token-file).",
      loading: "Loading…",
      tabList: "List", tabStats: "Statistics", hideMine: "Hide my games",
      memoryOnly: "History is not saved to disk: only what the server holds since it started shows here.",
      filterKind: "Kind", filterState: "State", any: "all",
      kind: { game: "game", series: "series", match: "bot match", "match-series": "bot series" },
      state: { on: "on", over: "over", abandoned: "abandoned" },
      col: { kind: "Kind", started: "Started", lastMove: "Last move", size: "Pitch", bots: "Level / bots", starter: "Starts",
        state: "State and ending", moves: "Moves", score: "Series", admin: "Admin" },
      shown: (n, total) => "Showing " + n + " of " + total + ".",
      more: "More", empty: "No entries.",
      player: "player", bot: "bot", mine: "mine",
      ending: { goal: "goal", "own-goal": "own goal", stuck: "stuck", resign: "resigned" },
      wins: (who) => who + " wins",
      openEntry: (kind, when) => "Open: " + kind + ", " + when,
      backToList: "← List",
      gamesH: "Games of the series", gameN: (n) => "Game " + n,
      goalPlayer: "the player scores here", goalBot: "the bot scores here",
      unfinished: "Not the end: this is the position when it was opened, read-only.",
      facts: { kind: "Kind", id: "Id", started: "Started", lastMove: "Last move", size: "Pitch", level: "Level", bots: "Bots",
        human: "The player plays", starter: "Starts", state: "State", moves: "Moves", passes: "Passes", seed: "Seed", opening: "Opening", admin: "My game" },
      humanSeat: { first: "first, in blue", second: "second, in red" },
      yes: "yes", no: "no",
      stats: {
        generated: (when) => "As of " + when + ".",
        totalsH: "Totals", totals: { games: "games against a bot", series: "series", matches: "bot matches", matchSeries: "bot series" },
        browsers: "browsers", browsersNote: "The number of distinct browsers, not people.",
        byKindH: "Games by kind", byKind: { single: "single games", inSeries: "games in a series", match: "bot matches" },
        byLevelH: "Games by bot level",
        endingsH: "How games against a bot ended",
        endings: { humanWon: "player won", botWon: "bot won", resign: "resigned", unfinished: "on", abandoned: "abandoned" },
        stuckH: "Games ended by a stuck side", stuck: { human: "player stuck", bot: "bot stuck" },
        stuckNote: "These games are already counted above as a win for the other side.",
        abandonedNote: (m) => "Abandoned: no move for " + m + " min, or cut by a server restart.",
        averageH: "Average length in moves (finished)", average: { game: "games against a bot", match: "bot matches" },
        perHourH: "Started in the last 48 hours (UTC)", perDayH: "Started per day (UTC)",
        count: "Count", none: "—",
        barLabel: (when, n) => when + ": " + n
      }
    }
  }
};
