# Solutions to chapter 0

Solutions to the pen-and-paper and code exercises of [chapter 0](../00-preface-and-the-game.md). The check-yourself answers are in the chapter, under each question.

## Exercise 0.1

### (a) The first two passes

**From the centre of the empty board.** The ball is on $(4, 5)$. Its eight neighbours are $(3, 4)$, $(4, 4)$, $(5, 4)$, $(3, 5)$, $(5, 5)$, $(3, 6)$, $(4, 6)$ and $(5, 6)$. No segment is drawn, none of the eight segments runs along a side, and all eight targets lie inside the field. So all **8 passes are legal**. None of the targets is occupied (no segment touches them and none lies on a side), so **every one of them ends the move**.

**After the first player's pass `N`.** The segment from $(4, 5)$ to $(4, 4)$ is now drawn, the ball is on $(4, 4)$, and it is the second player's turn. From $(4, 4)$:

- the pass `S` back to $(4, 5)$ would use the drawn segment, so it is illegal;
- the other seven passes, to $(3, 3)$, $(4, 3)$, $(5, 3)$, $(3, 4)$, $(5, 4)$, $(3, 5)$ and $(5, 5)$, use fresh segments inside the field, so they are legal.

The only occupied points are $(4, 5)$ and $(4, 4)$, the ends of the drawn segment (and the side points, far away). None of the seven targets is occupied, so **7 legal passes, each ending the move**. Note that $(3, 5)$ and $(5, 5)$ are neighbours of the occupied point $(4, 5)$ but are not themselves occupied: "occupied" means *touched by a segment*, not *next to one*.

### (b) The earliest pass that can bounce

**The answer is pass 3.** A pass bounces when it lands on a point that was occupied before it: a side point, or a point touched by a drawn segment ([section 0.2.2](../00-preface-and-the-game.md#022-the-rules-precisely)).

**Pass 1 cannot bounce.** No segment is drawn yet, and none of the centre's eight neighbours is a side point (part (a)), so every target is free.

**Pass 2 cannot bounce.** After pass 1 the ball is on a neighbour $p = (x, y)$ of the centre, with $3 \le x \le 5$ and $4 \le y \le 6$. Its own neighbours therefore have $2 \le x \le 6$ and $3 \le y \le 7$: all of them are inside the field, away from the sides ($x = 0$, $x = 8$, $y = 0$, $y = 10$), so none is a side point. Exactly one segment is drawn, the one from the centre to $p$, so the only touched points are the centre and $p$ itself. The ball cannot pass to $p$, where it already is; and the only way from $p$ to the centre is the segment just drawn, which cannot be used again. So every legal second pass lands on a free point.

**Pass 3 can bounce.** Take the passes `N`, `E`, `SW`:

1. the first player plays `N`, from $(4, 5)$ to $(4, 4)$; $(4, 4)$ was free, so the move ends;
2. the second player plays `E`, from $(4, 4)$ to $(5, 4)$; $(5, 4)$ was free, so the move ends;
3. the first player plays `SW`, from $(5, 4)$ to $(4, 5)$, a step of $-1$ in $x$ and $+1$ in $y$ ($y$ grows downwards). The segment from $(5, 4)$ to $(4, 5)$ has not been drawn, so the pass is legal; but $(4, 5)$, the centre, is touched by the segment of pass 1. The target was occupied before the pass, so **the ball bounces** and the first player must pass again.

**What this shows.** A bounce needs an occupied point that the ball can reach along a segment *not yet drawn*. Early in the game the only occupied points near the ball are the ends of the few segments drawn, and the ball usually stands on one end of the last one; to bounce, it must come back to an occupied point along a new segment, which takes at least one more step. That is why the opening is quiet, every move one pass long and $\lvert A(s) \rvert$ small ([section 0.3.2](../00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)), and why the number of moves explodes only later, once drawn segments are dense enough for bounces to chain.
