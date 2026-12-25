#!/usr/bin/env python3
"""Build docs/book/guide-intuitions.md: the book read through its intuitions only.

Every "### N.M.1 Intuition: ..." section of chapters 0-12 is copied verbatim, in
book order. Between two intuitions whose ideas do not join by themselves, the guide
adds a short connecting point (BRIDGES below, keyed by the section the point leads
into). Nothing of the book's own text is reworded: rerun this script after the
chapters change and the guide follows them.

    python3 docs/book/tools/intuition_guide.py            # write the guide
    python3 docs/book/tools/intuition_guide.py --check    # exit 1 if it is stale

Standard library only.
"""
import re
import sys
from pathlib import Path

BOOK = Path(__file__).resolve().parent.parent
OUT = BOOK / "guide-intuitions.md"
INTUITION = re.compile(r"^### (\d+)\.(\d+)\.1 Intuition: (.+)$")

# Connecting points, keyed by "chapter.section" of the intuition they lead into.
# Written for this guide; they are not the book's words.
BRIDGES = {
    "0.2": (
        "**Why a game.** Machine learning is easiest to learn where you can see the answer, "
        "and in a game you can: a program wins or loses, and two programs can play a thousand "
        "games while you count. Paper soccer's rules fit on a postcard, yet a good program for it "
        "has to search, evaluate and learn. So the guide starts where the book does: with the game "
        "([section 0.1.1](00-preface-and-the-game.md#011-why-a-game))."
    ),
    "1.1": (
        "**What chapter 0 sets up without an intuition.** Four things from chapter 0 return in "
        "later intuitions as if known. (1) *Determinism*: a bot that searches by a fixed amount of "
        "work is a function, the same position gives the same move; where randomness is wanted it "
        "comes from a written-down *seed*, so even a random run repeats exactly. The price: two such "
        "bots replay the same game for ever unless their starts differ "
        "([0.3.4](00-preface-and-the-game.md#034-determinism-and-seeds)). (2) *Keep a slow, "
        "obviously correct copy*: the rules exist twice, a readable engine and a fast one, tested "
        "against each other ([0.2.3](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules)). "
        "(3) *The cast*: bots have names (the progress alpha-beta bots, the Monte Carlo bot, the "
        "retreat bot, the trap-aware search, the goal-access search, the learned search); a level is "
        "a seat in the app, and **level 5** always means the learned search, the strongest "
        "([0.4.1](00-preface-and-the-game.md#041-the-five-levels-of-the-app)). (4) *The running "
        "example*: the owner's game against the Monte Carlo bot, after 148 passes; the bot had 185 "
        "moves, 15 of them safe, and chose a losing one. Why it did is the question that opens the "
        "map of futures ([0.5](00-preface-and-the-game.md#05-the-running-example))."
    ),
    "1.3": (
        "Minimax is exact, but it visits the whole tree, and the tree is far too big. The first "
        "saving comes from noticing that some branches cannot change the answer."
    ),
    "1.4": (
        "Pruning saves most when the best move is tried first: every later move is then refuted "
        "quickly. So the *order* in which moves are searched matters, and the search wants a good "
        "guess of it before it starts."
    ),
    "1.5": (
        "These ideas decide *which* positions the search visits. The next ones decide what each "
        "visit costs: a search that visits twice as many positions in the same time sees further "
        "(chapter 10 puts a price on it), so the small questions asked at every node must be cheap."
    ),
    "1.7": (
        "Fast positions and no repeated work let the search go as deep as it is allowed to. "
        "Who decides how deep?"
    ),
    "1.10": (
        "Both kinds of search so far guess at their leaves: one with an evaluation, the other with "
        "random playouts. Near the end of a game, guessing can sometimes be replaced by certainty."
    ),
    "2.1": (
        "Every search of chapter 1 except the solver stops at leaves it cannot prove and must still "
        "give each one a number. Chapter 1 took that number for granted; chapter 2 asks where it "
        "comes from."
    ),
    "2.3": (
        "A checklist weighs impressions of the position as it is. Knowledge can also be a *plan*: "
        "a reason to prefer positions that look worse now. The project's most surprising piece of "
        "hand-written knowledge was such a plan."
    ),
    "2.5": (
        "Retreat and phases are about *where* the ball should be. A sharper question is whether the "
        "ball can still get anywhere at all: the board only fills, and some routes close for good."
    ),
    "3.1": (
        "Retreat, phases, goal access and fitted weights are all claims that one bot is stronger "
        "than another. A position-by-position check cannot settle such a claim; only whole games "
        "can, many of them, read correctly. Reading them is chapter 3."
    ),
    "3.4": (
        "A fit can only be as fair as the games it is given. If one bot always moved first, or met "
        "only weak opponents, its rating would measure its schedule as much as the bot."
    ),
    "3.7": (
        "Knowing a match's finest mark before it is played is half of planning it. The other half "
        "is deciding, also before it is played, what each possible result will mean."
    ),
    "3.8": (
        "Rules, intervals and resolutions all take the ratings themselves as a fair description of "
        "the bots. The chapter's last check questions that."
    ),
    "4.1": (
        "Back to section 2.6: fitting weights so that a score predicts who won was already learning "
        "from data, done for one hand-written formula. Chapter 4 makes that idea general. From here "
        "on, every \"is it better?\" is answered with chapter 3's tools."
    ),
    "4.5": (
        "Scaled features let the fit reach the bottom of the valley quickly. But the bottom of the "
        "valley *for these examples* is not the goal: 4.1.1 said the goal is new questions."
    ),
    "4.7": (
        "Held-out loss grades a model with one number. To know what to fix, split that number into "
        "the kinds of good a forecast can have."
    ),
    "5.4": (
        "The answer, worked out by hand in section 5.3.3: about 7% that the bot wins, and the bot "
        "did lose. But the network's answers are only as good as its numbers, and the next question "
        "is how one example with a known result should change them."
    ),
    "5.8": (
        "Training ends with a model on the training machine. A model is useful only where it plays: "
        "at the leaves of the engine's search, written in another language."
    ),
    "5.10": (
        "A faithful, fast and repeatable network can now sit inside the search as the learned "
        "search (level 5), and be compared on chapter 3's scale with the linear model it replaced."
    ),
    "6.1": (
        "Chapters 4 and 5 took their rows as given: positions labelled with who won. Where did those "
        "games come from? The project's bots played them against themselves, and that changes the "
        "learning problem."
    ),
    "6.8": (
        "The project paid for every label by playing a game to its end. Two ideas of reinforcement "
        "learning use games more cleverly; the project did not use them, but they show where the "
        "field went from here."
    ),
    "7.1": (
        "AlphaZero's network reads the board itself. The project's models read a short list of "
        "numbers computed from the board. What such a list can carry, and what it cannot, is "
        "chapter 7."
    ),
    "7.3": (
        "The project tried the raw end once, with an input much closer to the board than its "
        "fifteen designed numbers."
    ),
    "7.4": (
        "Any input, raw or designed, can be checked against facts the game guarantees. The "
        "simplest such fact is a symmetry."
    ),
    "7.5": (
        "From the raw end back to designed features: the most promising new feature measured "
        "distance in the way the rules of the bounce suggest."
    ),
    "8.1": (
        "Richer inputs did not help. Perhaps the inputs are not the bottleneck. Chapter 8 asks what "
        "else limits the released network: its labels, its data, or what it is trained to predict. "
        "First the labels."
    ),
    "8.2": (
        "If early positions are close to coin tosses, a model's *values* there are a weak thing to "
        "grade it by. A search uses its evaluation in another way."
    ),
    "8.3": (
        "Both grades, value and order, need a truth to compare with. Game results are noisy "
        "(8.1); a cleaner truth costs computing."
    ),
    "8.5": (
        "If better labels are out of reach, the cheapest lever left is quantity: labels of the same "
        "kind, more of them."
    ),
    "8.6": "Or the same games can be asked more than one question.",
    "9.1": (
        "Chapters 7 and 8 asked how to make the model better, and mostly heard \"no gain\". Chapter 9 "
        "turns the question round: instead of improving the parts, find where the whole bot loses "
        "its games, and what would have changed the result."
    ),
    "10.1": (
        "Chapter 9's exchange rate made the search route the cheaper one for level 5: twice the "
        "nodes was worth more than any training idea tried. Chapter 10 takes that route."
    ),
    "11.1": (
        "Speed helps every move alike. Chapter 9 also found *when* the losses begin: early in the "
        "game. A second programme spent more effort exactly there, in the opening, and taught more "
        "about the limits of measurement than about openings."
    ),
    "12.1": (
        "\"Not proven\" is a respectable verdict only if the rule that produced it was written "
        "before the games. Chapter 12 collects the method every chapter has used, from the question "
        "to the record."
    ),
    "12.3": "A rule sealed in advance will often say \"no\". What is a \"no\" worth?",
}

CLOSING = (
    "**Back to the start.** The guide ends where chapter 0 ended: with the project's three habits "
    "([section 0.6](00-preface-and-the-game.md#06-what-the-rest-of-the-book-does-with-all-this)). "
    "*Measure, do not assume* is chapters 3, 10 and 11; *decide before you look* is the sealed "
    "envelope of chapter 12; *keep a reference* is the two engines of chapter 0, the checksums of "
    "chapter 10 and the tuning fork of chapter 12."
)

INTRO = """\
# A guide through the book by its intuitions

Every section of the book opens with an **intuition**: the idea in plain words, with an everyday picture and no formulas ([section 0.1.4](00-preface-and-the-game.md#014-how-each-chapter-teaches)). This guide collects all of them, **word for word and in book order**, so that they can be read as one continuous text: a first pass through the whole book, a revision sheet, or a map to come back to.

Where two consecutive intuitions do not join by themselves, the guide adds a short **connecting point**, set apart as a quotation and marked ↳. Those points are the guide's own words; everything else is the book's. Each intuition links back to its section, where the mathematics and the case study follow.

The guide ends with an assessment: [does the path of intuitions cover the book in a natural way?](#does-the-path-cover-the-book)

The guide is generated by [`tools/intuition_guide.py`](tools/intuition_guide.py) from the chapters; it changes when they do.
"""


def slug(heading: str) -> str:
    """GitHub's anchor for a heading."""
    s = heading.strip().lower()
    s = re.sub(r"[^\w\- ]", "", s)
    return s.replace(" ", "-")


def collect():
    """Yield (chapter file, chapter title, number, title, heading, body) per intuition."""
    for path in sorted(BOOK.glob("[0-9][0-9]-*.md")):
        lines = path.read_text(encoding="utf-8").split("\n")
        chapter = lines[0].lstrip("# ").strip()
        i = 0
        while i < len(lines):
            m = INTUITION.match(lines[i])
            if not m:
                i += 1
                continue
            j = i + 1
            while j < len(lines) and not lines[j].startswith("#"):
                j += 1
            body = "\n".join(lines[i + 1 : j]).strip()
            body = body.replace("](#", f"]({path.name}#")  # in-chapter links keep working here
            yield path.name, chapter, f"{m[1]}.{m[2]}", m[3], lines[i][4:], body
            i = j


def build() -> str:
    items = list(collect())
    seen = {n for _, _, n, _, _, _ in items}
    unknown = sorted(set(BRIDGES) - seen)
    if unknown:
        raise SystemExit(f"intuition_guide: bridges lead into no intuition: {unknown}")
    out = [INTRO]
    current = None
    for name, chapter, num, title, heading, body in items:
        if name != current:
            current = name
            out.append(f"## {chapter}\n")
        if num in BRIDGES:
            out.append(f"> ↳ {BRIDGES[num]}\n")
        out.append(f"### {heading}\n")
        out.append(f"*From [section {num}]({name}#{slug(heading)}).*\n")
        out.append(body + "\n")
    out.append("## Closing\n")
    out.append(f"> ↳ {CLOSING}\n")
    words = sum(len(b.split()) for *_, b in items)
    bridge_words = sum(len(b.split()) for b in BRIDGES.values()) + len(CLOSING.split())
    out.append(
        (BOOK / "tools" / "intuition_guide_summary.txt")
        .read_text(encoding="utf-8")
        .replace("{intuitions}", str(len(items)))
        .replace("{bridges}", str(len(BRIDGES)))
        .replace("{words}", f"{words:,}".replace(",", " "))
        .replace("{bridge_words}", f"{bridge_words:,}".replace(",", " "))
    )
    return "\n".join(out).rstrip() + "\n"


def main():
    text = build()
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("intuition_guide: guide-intuitions.md is stale; rerun the tool", file=sys.stderr)
            sys.exit(1)
        print("intuition_guide: up to date")
        return
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(BOOK.parent.parent)}")


if __name__ == "__main__":
    main()
