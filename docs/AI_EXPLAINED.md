# AI Explained

AI lives in `src/ai/player_ai.lua` and is separated from rendering and input.

## How AI Players Think
Every tick, each AI-controlled player evaluates:
1. **Possession State**: Does my team have the ball, does the opponent have it, or is it loose?
2. **Tactical Role & Formation Anchor**: Each player has a home zone (`GK`, `DEF`, `MID`, `FWD`) that shifts dynamically with the ball's X position.
3. **Decision Scoring**:
   - **Shooting**: High score when inside shooting range with low defensive pressure and strong finishing/long-shot attributes. Defenders rarely shoot from distance; forwards shoot aggressively in the box.
   - **Passing / Through Balls**: Evaluates teammates by forward progression, openness, and passing lane clearance. Midfielders prioritize creative through balls.
   - **Clearing**: Triggered under heavy pressure deep in the defensive third.
   - **Defending**: Closest defender presses the ball carrier while teammates hold shape and mark runners.

## Debugging AI Live
Open **Developer Mode (`F10`) -> Section 4: AI Debugger** to:
- Inspect any AI player's current state, target, and distance to ball.
- Read plain-English explanations for why they chose to pass, shoot, clear, or press.
- View live `shoot`, `pass`, and `clear` decision scores.
- Temporarily **Pause AI**, **Force an Action**, or **Change Tactical Role** without corrupting the AI state machine.
