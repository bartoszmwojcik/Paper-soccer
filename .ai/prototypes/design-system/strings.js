/* strings.js — UI text of the connected screens, Polish (default) and English.
 * Both languages must have the same keys (check-ds.mjs). Polish addresses the
 * player without gender-marked past tense ("Nie masz ruchu", not "Utknąłeś"). */
(function (root) {
  "use strict";
  var STR = {
    pl: {
      title: "Piłkarzyki na kartce", settings: "Ustawienia", theme: "Motyw", light: "jasny", night: "noc",
      language: "Język", dots: "Zaznaczaj zajęte punkty",
      subStart: "Gra z botem na kartce w kratkę",
      subGame: function (lvl, size) { return "Ty kontra bot · poziom " + lvl + " · boisko " + size; },
      newGameH: "Nowa gra", startIntro: "Wybierz boisko i przeciwnika. Wygrywa ten, kto wbije piłkę do bramki rywala.",
      boardSize: "Boisko", size10: "dłuższe", size8: "kwadratowe, krótsza gra",
      botLevel: "Poziom bota", levelsProposal: "Propozycja: liczba poziomów i ich nazwy nie są jeszcze ustalone (R11, Q03).",
      levels: [["1", "łatwy", "alfa-beta, głębokość 2"], ["2", "średni", "głębsza alfa-beta"], ["3", "trudny", "MCTS"]],
      whoFirst: "Kto zaczyna", firstYou: "Ty", firstYouHint: "rysujesz niebieskim, grubą kreską",
      firstBot: "Bot", firstBotHint: "ty rysujesz czerwonym, cienką kreską",
      firstProposal: "Propozycja: kto zaczyna jest otwarte (Q04). Niebieski długopis zawsze należy do tego, kto zaczyna.",
      startGame: "Zacznij grę", moves: "Ruchy", noMoves: "Jeszcze pusto — pierwszy ruch pojawi się tutaj.",
      undo: "Cofnij ruch", resign: "Poddaj partię", again: "Zagraj jeszcze raz", change: "Zmień ustawienia",
      protoOnly: "Tylko w prototypie", jump: "Skocz do stanu:",
      simNote: "Bot jest symulowany w przeglądarce (losowy z ciągiem do bramki), nie jest to bot R11. Stany wyników to deterministycznie wylosowane partie.",
      penName: ["niebieski długopis", "czerwony długopis"], penLine: ["gruba kreska", "cienka kreska"],
      you: "Ty", bot: function (l) { return "Bot · poziom " + l; },
      turnYou: "Twój ruch — ", turnAgain: "Odbicie — podajesz jeszcze raz, ", turnBot: "Ruch bota — ",
      startHint: "Piłka leży na środku boiska. Kółka pokazują, dokąd możesz podać.",
      botStart: "Bot zaczyna. Za chwilę narysuje pierwszy ruch.",
      bounceHint: "Piłka trafiła na zajęty punkt, więc podajesz dalej.",
      lastMove: function (who, n, bounces) {
        var s = who + " zagrał " + n + (n === 1 ? " podanie" : n < 5 ? " podania" : " podań");
        if (bounces) s += " i odbił się " + bounces + (bounces === 1 ? " raz" : " razy") + " — zajęty punkt oznacza kolejne podanie";
        return s + ".";
      },
      youName: "Ty", botName: "Bot", youPlayed: function (n, bounces) {
        var s = "Twój ostatni ruch: " + n + (n === 1 ? " podanie" : n < 5 ? " podania" : " podań");
        return s + (bounces ? ", odbicia: " + bounces : "") + ".";
      },
      goalTopYou: "tu strzelasz ty", goalTopBot: "tu strzela bot",
      warn: {
        used: "Tą kreską już grano — każdy odcinek tylko raz.", side: "Nie wolno podawać wzdłuż bandy.",
        "not-neighbour": "Podajesz tylko do sąsiedniego punktu.", "off-board": "Ten punkt leży poza boiskiem.",
        "not-goal-mouth": "Do bramki podajesz tylko ze światła bramki.", botTurn: "Teraz rysuje bot — poczekaj na swój ruch."
      },
      dirs: { "0,-1": "w górę", "1,-1": "w górę w prawo", "1,0": "w prawo", "1,1": "w dół w prawo", "0,1": "w dół", "-1,1": "w dół w lewo", "-1,0": "w lewo", "-1,-1": "w górę w lewo" },
      passTo: function (d, goal) { return "Podaj " + d + (goal ? " — do bramki" : ""); },
      boardLabel: function (size, n, x, y) { return "Boisko " + size + ". Narysowano " + n + " podań. Piłka w kolumnie " + (x + 1) + ", rzędzie " + (y + 1) + "."; },
      result: {
        goal: ["Gol!", "Wygrywasz.", "Piłka wpadła do bramki bota."],
        "bot-goal": ["Gol bota", "Przegrywasz.", "Bot wbił piłkę do twojej bramki."],
        "own-goal": ["Gol samobójczy", "Przegrywasz.", "Piłka trafiła do twojej własnej bramki."],
        "bot-own-goal": ["Samobój bota!", "Wygrywasz.", "Bot podał piłkę do własnej bramki."],
        stuck: ["Nie masz ruchu", "Przegrywasz.", "Z tego punktu nie prowadzi już żadne wolne podanie."],
        "bot-stuck": ["Bot utknął", "Wygrywasz.", "Bot nie miał już żadnego wolnego podania."],
        resign: ["Partia poddana", "Przegrywasz.", "Poddanie partii kończy grę od razu."]
      },
      facts: { board: "Boisko", level: "Bot", moves: "Ruchy", passes: "Podania", pen: "Twój długopis" },
      levelN: function (l) { return "poziom " + l; }
    },
    en: {
      title: "Paper Soccer", settings: "Settings", theme: "Theme", light: "light", night: "night",
      language: "Language", dots: "Mark occupied points",
      subStart: "A game against the bot on squared paper",
      subGame: function (lvl, size) { return "You vs the bot · level " + lvl + " · " + size + " pitch"; },
      newGameH: "New game", startIntro: "Pick the pitch and your opponent. Whoever puts the ball into the other goal wins.",
      boardSize: "Pitch", size10: "longer", size8: "square, shorter game",
      botLevel: "Bot level", levelsProposal: "Proposal: the number of levels and their names are not settled yet (R11, Q03).",
      levels: [["1", "easy", "alpha-beta, depth 2"], ["2", "medium", "deeper alpha-beta"], ["3", "hard", "MCTS"]],
      whoFirst: "Who starts", firstYou: "You", firstYouHint: "you draw in blue, the thick line",
      firstBot: "The bot", firstBotHint: "you draw in red, the thin line",
      firstProposal: "Proposal: who starts is open (Q04). The blue pen always belongs to whoever starts.",
      startGame: "Start the game", moves: "Moves", noMoves: "Nothing yet — the first move will be written here.",
      undo: "Undo move", resign: "Resign", again: "Play again", change: "Change settings",
      protoOnly: "Prototype only", jump: "Jump to state:",
      simNote: "The bot is simulated in the browser (random, pulled towards its goal); it is not the R11 bot. Result states are deterministically generated games.",
      penName: ["blue pen", "red pen"], penLine: ["thick line", "thin line"],
      you: "You", bot: function (l) { return "Bot · level " + l; },
      turnYou: "Your move — ", turnAgain: "Bounce — pass again, ", turnBot: "Bot's move — ",
      startHint: "The ball is on the centre spot. The rings show where you can pass.",
      botStart: "The bot starts. It will draw its first move in a moment.",
      bounceHint: "The ball landed on an occupied point, so you pass again.",
      lastMove: function (who, n, bounces) {
        var s = who + " made " + n + (n === 1 ? " pass" : " passes");
        if (bounces) s += " and bounced " + (bounces === 1 ? "once" : bounces + " times") + " — landing on an occupied point means passing again";
        return s + ".";
      },
      youName: "You", botName: "The bot", youPlayed: function (n, bounces) {
        return "You made " + n + (n === 1 ? " pass" : " passes") + (bounces ? ", bouncing " + bounces + "×" : "") + ".";
      },
      goalTopYou: "you score here", goalTopBot: "the bot scores here",
      warn: {
        used: "That line is already drawn — each segment only once.", side: "You can't pass along the side.",
        "not-neighbour": "You can only pass to a neighbouring point.", "off-board": "That point is off the pitch.",
        "not-goal-mouth": "You can only pass into the goal from the goal mouth.", botTurn: "The bot is drawing — wait for your move."
      },
      dirs: { "0,-1": "up", "1,-1": "up and right", "1,0": "right", "1,1": "down and right", "0,1": "down", "-1,1": "down and left", "-1,0": "left", "-1,-1": "up and left" },
      passTo: function (d, goal) { return "Pass " + d + (goal ? " — into the goal" : ""); },
      boardLabel: function (size, n, x, y) { return size + " pitch. " + n + " passes drawn. The ball is at column " + (x + 1) + ", row " + (y + 1) + "."; },
      result: {
        goal: ["Goal!", "You win.", "The ball went into the bot's goal."],
        "bot-goal": ["The bot scores", "You lose.", "The bot put the ball into your goal."],
        "own-goal": ["Own goal", "You lose.", "The ball went into your own goal."],
        "bot-own-goal": ["Bot's own goal!", "You win.", "The bot passed into its own goal."],
        stuck: ["No move left", "You lose.", "No free pass leads out of this point."],
        "bot-stuck": ["The bot is stuck", "You win.", "The bot had no free pass left."],
        resign: ["You resigned", "You lose.", "Resigning ends the game at once."]
      },
      facts: { board: "Pitch", level: "Bot", moves: "Moves", passes: "Passes", pen: "Your pen" },
      levelN: function (l) { return "level " + l; }
    }
  };
  if (typeof module !== "undefined" && module.exports) module.exports = STR;
  else root.PSStrings = STR;
})(this);
