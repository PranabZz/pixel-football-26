# AI System Architecture

The AI spans `game/ai.lua` (tactical context, lane risk, xG shooting, open-space dribbling) and `game/match.lua` (on-ball decision execution, off-ball support, defensive pressing, set-piece organization, and goalkeeper logic).

## 1. Dynamic Tactical Positioning
Formation coordinates (`Match.FORMATIONS`, 12 formations) act as **reference anchors**, never fixed spots. Each frame, `AI.updateContext` evaluates:
- Current phase (attacking vs defending vs transition).
- Ball location and horizontal team compactness shift.
- Role leashes (`DEF` holds the back line, `MID` links zones, `FWD` pushes shoulders of defenders).
- Teammate spacing repulsion (`95px` minimum separation) to prevent huddling.

## 2. Five Team Tactical Styles (`Match.TACTICS`)
- **Gegenpress**: High defensive line, 2 active pressers, aggressive counter-pressing.
- **Tiki-Taka**: High pass frequency, short support triangles, low long-ball rate.
- **Counter**: Deeper defensive block, rapid forward transitions and through balls.
- **Park Bus**: Compact low block, strong tackle aggression, long clearances under pressure.
- **Long Ball**: Direct vertical outlets toward tall/fast forwards.

## 3. Four-Way Attacking Variety (`M:ai`)
Each AI team rotates through four attacking plans every 5.5–10 seconds so matches never repeat a single scoring pattern:
1. **`cross_header`**: Central players switch play wide; wingers drive into wide channels and deliver lofted aerial crosses (`crossBall(p, "lofted")`) for box runners to attack with headers.
2. **`long_range`**: Skilled `MID`/`FWD` players with space outside the penalty area (`185–315` units from goal) unleash powerful normal or curved long shots.
3. **`dribble`**: Ball carriers drive 1-on-1 at defenders with diagonal cut-inside feints toward goal corners.
4. **`pass_combo`**: Rapid short wall-passes and incisive through balls (`passDistGate = 140`) to unlock crowded penalty boxes.

## 4. Shooting & Passing Intelligence
- **`AI.shouldShoot`**: Evaluates distance, angle, box presence, defender lane blocks, and role-based shot quality (`Attr.shotProfile` — strikers finish inside the box, midfielders threaten from range, defenders prioritize passing/clearing).
- **`AI.laneRisk`**: Scores how close opposing defenders are to a candidate pass segment so AI avoids passing straight into interceptions.
- **`AI.dribbleVector`**: Computes an attention-weighted open-space gradient steering carriers away from nearby defenders while progressing toward goal.

## 5. Goalkeeper & Set-Piece AI
- **Goalkeeper (`M:aiKeeper`)**: Narrows shooting angles inside the 6-yard box, dives on predicted on-target trajectories, backpedals to the goal line to catch high chips/lobs, and distributes via short pass, throw, targeted outlet, or long punt within 6 seconds.
- **Free Kicks & Corners**: Analyzes distance and angle to place a perpendicular shoulder-to-shoulder wall (2–4 defenders for central FKs, 0 for long FKs), 1-to-1 box marking, near/far-post runners, and wall-aware GK positioning.
