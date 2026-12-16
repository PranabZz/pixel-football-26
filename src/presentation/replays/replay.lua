-- Pure-Lua instant Goal & Foul replay ring buffer (zero love.* calls, headless-testable).
-- Records real gameplay snapshots at 30fps and plays back goals or confirmed fouls in slow-motion
-- without advancing the match clock or re-simulating physics.
local Pacing = require("src.gameplay.match.pacing")
local Replay = {}
Replay.__index = Replay

local RATE = 1 / 30       -- 30 snapshots/sec
local MAX_FRAMES = 150    -- 5.0 seconds of rolling history

local function cloneNetSide(n)
  if not n then return nil end
  return {
    bulge = n.bulge or 0, vel = n.vel or 0,
    iy = n.iy or 0, iz = n.iz or 0,
    ripple = n.ripple or 0,
  }
end

local function cloneArc(arc)
  if not arc or #arc == 0 then return nil end
  local out = {}
  for i = 1, #arc do
    local pt = arc[i]
    out[i] = { x = pt.x, y = pt.y, z = pt.z, life = pt.life }
  end
  return out
end

function Replay.new()
  return setmetatable({
    buf = {},
    acc = 0,
    active = false,
    kind = "goal",         -- "goal" | "foul"
    playIdx = 1,
    playAcc = 0,
    speed = 0.52,
    zoom = 1.0,
    label = "",
    goalTeam = 0,
    focus = nil,           -- { offenderTeam, offenderSlot, victimTeam, victimSlot, x, y }
    pending = false,       -- waiting for goal celebration to finish
    pendingT = 0,
    clipT = 0,
    savedClip = nil,
    lastGoalCount = 0,
    lastFoulSeq = 0,
    lastCloseSeq = 0,
    closePending = nil,
    closePendingT = 0,
    closeSavedClip = nil,
    closeCooldown = 0,
    clip = nil,
  }, Replay)
end

function Replay:reset()
  self.buf = {}
  self.acc = 0
  self.active = false
  self.kind = "goal"
  self.speed = 0.52
  self.zoom = 1.0
  self.focus = nil
  self.pending = false
  self.pendingT = 0
  self.clipT = 0
  self.savedClip = nil
  self.clip = nil
  self.lastGoalCount = 0
  self.lastFoulSeq = 0
  self.lastCloseSeq = 0
  self.closePending = nil
  self.closePendingT = 0
  self.closeSavedClip = nil
  self.closeCooldown = 0
  self.foulPending, self.foulSavedClip, self.slowFrom = nil, nil, nil
end

local function captureFrame(match)
  local b = match.ball
  local ownerIdx = nil
  local pls = {}
  for i, p in ipairs(match.players) do
    if b.owner == p then ownerIdx = i end
    pls[i] = {
      x = p.x, y = p.y, team = p.team, slot = p.slot, actorSlot = p.actorSlot or p.slot, role = p.role,
      num = p.num, name = p.name, stamina = p.stamina,
      state = p.state, anim = p.anim, t = p.t, kickAnim = p.kickAnim, celeAnim = p.celeAnim,
      dirx = p.dirx, diry = p.diry, sdx = p.sdx, sdy = p.sdy,
      ddx = p.ddx, ddy = p.ddy, dismissed = p.dismissed, cardT = p.cardT, cardRed = p.cardRed,
    }
  end
  return {
    ball = {
      x = b.x, y = b.y, z = b.z, vx = b.vx, vy = b.vy, vz = b.vz,
      rot = b.rot, ownerIdx = ownerIdx, arc = cloneArc(b.arc),
    },
    players = pls,
    net = match.net and { left = cloneNetSide(match.net.left), right = cloneNetSide(match.net.right) } or nil,
  }
end

-- Plays the foul clip: real speed up to ~0.45 s before contact, then slow motion through it.
function Replay:triggerFoulReplay(foul)
  if #self.buf < 8 then return false end
  local serious = (foul.isPenalty or (foul.severity or 1) >= 2)
  local tail = math.floor(Pacing.foulReplayTail * 30 + 0.5)
  local wantFrames = (serious and 66 or 50)
  local startI = math.max(1, #self.buf - wantFrames + 1)
  local clip = {}
  for i = startI, #self.buf do clip[#clip + 1] = self.buf[i] end
  self.clip = clip
  self.playIdx = 1
  self.playAcc = 0
  self.kind = "foul"
  self.speed = Pacing.foulReplaySlow
  self.slowFrom = math.max(1, #clip - tail - 14)
  self.zoom = serious and 1.18 or 1.10
  self.focus = {
    offenderTeam = foul.offenderTeam, offenderSlot = foul.offenderSlot,
    victimTeam = foul.victimTeam, victimSlot = foul.victimSlot,
    x = foul.x, y = foul.y,
  }
  local prefix = foul.isPenalty and "PENALTY FOUL: " or ((foul.severity or 1) >= 3 and "RED CARD FOUL: " or "FOUL: ")
  self.label = (prefix .. (foul.offenderName or "PLAYER") .. " - " .. (foul.reason or "FOUL")):upper()
  self.pending = false
  self.active = true
  return true
end

function Replay:triggerCloseChanceReplay(cc)
  if #self.buf < 8 then return false end
  -- ~44 frames at 0.52x = ~2.8s cinematic slow-motion close-chance replay!
  local wantFrames = 44
  local startI = math.max(1, #self.buf - wantFrames + 1)
  local clip = {}
  for i = startI, #self.buf do clip[#clip + 1] = self.buf[i] end
  self.clip = clip
  self.playIdx = 1
  self.playAcc = 0
  self.kind = "close_chance"
  self.slowFrom = nil
  self.speed = 0.52
  self.zoom = 1.24
  self.focus = { x = cc.x, y = cc.y, goalX = cc.goalX or cc.x, closeKind = cc.kind }
  self.label = cc.label or "SO CLOSE!"
  self.closePending = nil
  self.closeCooldown = 8.0
  self.active = true
  return true
end

function Replay:record(match, dt)
  if self.active then return end
  -- Never trigger replays during halftime, full-time, intro, or penalty shootouts
  if match.phase == "intro" or match.phase == "over" or match.phase == "shootout" then return end
  self.closeCooldown = math.max(0, (self.closeCooldown or 0) - dt)

  -- 1. Confirmed foul (foulSeq monotonic -> one replay per foul). The replay waits for the match's
  --    foul reaction window (out_of_play, cause "foul") to reach REPLAY_PENDING.
  local foul = match.lastFoul
  if foul and foul.seq and foul.seq > self.lastFoulSeq then
    self.lastFoulSeq = foul.seq
    self.closePending = nil
    self.foulPending, self.foulPendingT, self.foulSavedClip = foul, Pacing.foulReplayTail, nil
  end
  if self.foulPending then
    local oop = match.outOfPlay
    if match.phase ~= "out_of_play" or not oop or oop.cause ~= "foul" then
      self.foulPending, self.foulSavedClip = nil, nil   -- state changed (fast sim, period end): no replay
    else
      if not self.foulSavedClip then
        self.foulPendingT = self.foulPendingT - dt
        if self.foulPendingT <= 0 and #self.buf >= 8 then
          local c = {}
          for i = math.max(1, #self.buf - 66 + 1), #self.buf do c[#c + 1] = self.buf[i] end
          self.foulSavedClip = c
        end
      end
      if oop.state == "REPLAY_PENDING" and self.foulSavedClip then
        local f = self.foulPending
        self.buf, self.foulPending, self.foulSavedClip = self.foulSavedClip, nil, nil
        if self:triggerFoulReplay(f) then
          if match.notifyOutOfPlayReplayStart then match:notifyOutOfPlayReplayStart() end
          return
        end
      end
    end
  end

  -- 2. Detect new goal scored (always takes priority over close-chance replays!)
  local totalGoals = (match.score[1] or 0) + (match.score[2] or 0)
  if totalGoals > self.lastGoalCount then
    self.lastGoalCount = totalGoals
    self.closePending = nil
    self.pending = true
    self.clipT = 0.70       -- freeze the goal buildup + shot + net bulge clip at 0.70s
    self.savedClip = nil
    self.pendingT = 3.40    -- wait until scorer reaches corner flag & finishes celebration
    local scorer = match.scorerPlayer or match.ball.lastTouch
    local sTeam = match.scorer or (scorer and scorer.team) or 1
    if scorer then
      local tShort = match.teams[scorer.team] and match.teams[scorer.team].short or ""
      self.label = ("#%d %s (%s)"):format(scorer.num or scorer.slot, (scorer.name or "GOAL"):upper(), tShort)
      self.goalTeam = scorer.team
    else
      self.label = "GOAL REPLAY"
      self.goalTeam = sTeam
    end
  end

  self.acc = self.acc + dt
  if self.acc >= RATE then
    self.acc = self.acc - RATE
    self.buf[#self.buf + 1] = captureFrame(match)
    if #self.buf > MAX_FRAMES then table.remove(self.buf, 1) end
  end

  -- 3. Detect qualifying Close-Chance (narrow post miss, over bar, post/bar rebound, reflex GK save)
  local cc = match.lastCloseChance
  if cc and cc.seq and cc.seq > (self.lastCloseSeq or 0) then
    self.lastCloseSeq = cc.seq
    if not self.pending and (self.closeCooldown or 0) <= 0 and match.phase ~= "goal" and match.phase ~= "break" then
      self.closePending = cc
      self.closePendingT = 0.25 -- capture brief follow-through so ball grazing post/bar is visible!
      self.closeSavedClip = nil
    end
  end
  if self.closePending and not self.pending then
    if self.closePendingT > 0 then
      self.closePendingT = self.closePendingT - dt
      if self.closePendingT <= 0 and #self.buf >= 12 then
        -- Freeze the exact shot/miss frames BEFORE the 2-second player reaction window overwrites the ring buffer!
        local startI = math.max(1, #self.buf - 88 + 1)
        local c = {}
        for i = startI, #self.buf do c[#c + 1] = self.buf[i] end
        self.closeSavedClip = c
      end
    end
    if self.closePendingT <= 0 then
      local oop = match.outOfPlay
      -- Wait for the full >=2.0s out-of-play reaction window to reach REPLAY_PENDING!
      if match.phase == "out_of_play" and oop then
        if oop.state == "REPLAY_PENDING" then
          local c = self.closePending
          local saved = self.closeSavedClip
          self.closePending = nil
          self.closeSavedClip = nil
          if saved and #saved >= 12 then
            self.buf = saved
          end
          if self:triggerCloseChanceReplay(c) then
            if match.notifyOutOfPlayReplayStart then match:notifyOutOfPlayReplayStart() end
            return
          end
        end
      elseif match.phase == "setpiece" then
        -- Fallback when a setpiece starts directly (e.g. direct test setup)
        local c = self.closePending
        local saved = self.closeSavedClip
        self.closePending = nil
        self.closeSavedClip = nil
        if saved and #saved >= 12 then self.buf = saved end
        self:triggerCloseChanceReplay(c)
        return
      elseif match.phase == "play" and (match.time - (self.closePending.t or 0)) > 2.2 then
        -- Ball stayed in play for >2.2s after a rebound -> discard closePending without interrupting live play!
        self.closePending = nil
        self.closeSavedClip = nil
      end
    end
  end

  if self.pending then
    if not self.savedClip then
      self.clipT = self.clipT - dt
      if self.clipT <= 0 and #self.buf >= 12 then
        local startI = math.max(1, #self.buf - 110 + 1)
        local c = {}
        for i = startI, #self.buf do c[#c + 1] = self.buf[i] end
        self.savedClip = c
      end
    end
    self.pendingT = self.pendingT - dt
    local sp = match.scorerPlayer
    local celeDone = (sp and sp.celePose and sp.t >= 1.35)
    if celeDone or self.pendingT <= 0 or match.phase ~= "goal" then
      self.pending = false
      self.slowFrom = nil
      self.kind = "goal"
      self.speed = 0.52
      self.zoom = 1.0
      self.focus = nil
      if self.savedClip then
        self.clip = self.savedClip
        self.savedClip = nil
        self.playIdx = 1
        self.playAcc = 0
        self.active = true
      else
        self:start(110)
      end
    end
  end
end

function Replay:start(maxFrames)
  if #self.buf < 12 then return false end
  self.slowFrom = nil
  maxFrames = maxFrames or 110
  local startI = math.max(1, #self.buf - maxFrames + 1)
  local clip = {}
  for i = startI, #self.buf do clip[#clip + 1] = self.buf[i] end
  self.clip = clip
  self.playIdx = 1
  self.playAcc = 0
  self.kind = "goal"
  self.speed = 0.52
  self.zoom = 1.0
  self.focus = nil
  self.active = true
  return true
end

function Replay:skip()
  self.active = false
  self.pending = false
end

function Replay:update(dt)
  if not self.active or not self.clip then return end
  local spd = (self.slowFrom and self.playIdx < self.slowFrom) and 1 or self.speed
  self.playAcc = self.playAcc + dt * spd
  while self.playAcc >= RATE do
    self.playAcc = self.playAcc - RATE
    self.playIdx = self.playIdx + 1
    if self.playIdx > #self.clip then
      self.active = false
      return
    end
  end
end

-- Returns smooth camera focus (fx, fy, zoom) keeping offender, victim & ball in frame for foul replays!
function Replay:cameraTarget(match)
  if not self.active or not self.clip then return nil end
  local f = self.clip[math.min(self.playIdx, #self.clip)]
  if not f then return nil end
  if self.kind == "foul" and self.focus then
    local off, vic
    for _, p in ipairs(f.players) do
      if p.team == self.focus.offenderTeam and p.slot == self.focus.offenderSlot then off = p end
      if p.team == self.focus.victimTeam and p.slot == self.focus.victimSlot then vic = p end
    end
    if off and vic then
      local fx = off.x * 0.42 + vic.x * 0.42 + f.ball.x * 0.16
      local fy = off.y * 0.42 + vic.y * 0.42 + f.ball.y * 0.16
      return fx, fy, self.zoom or 1.12
    end
    return self.focus.x or f.ball.x, self.focus.y or f.ball.y, self.zoom or 1.12
  elseif self.kind == "close_chance" and self.focus then
    -- Cinematic goalpost + ball framing so viewer clearly sees how close the attempt came!
    local gx = self.focus.goalX or f.ball.x
    local fx = f.ball.x * 0.52 + gx * 0.48
    local fy = f.ball.y * 0.56 + (match.H / 2) * 0.44
    return fx, fy, self.zoom or 1.24
  end
  return f.ball.x, f.ball.y, self.zoom or 1.0
end

-- Returns a lightweight match-like table Render.drawWorld can draw directly.
function Replay:view(match)
  if not self.active or not self.clip then return nil end
  local f = self.clip[math.min(self.playIdx, #self.clip)]
  if not f then return nil end
  local b = {
    x = f.ball.x, y = f.ball.y, z = f.ball.z,
    vx = f.ball.vx, vy = f.ball.vy, vz = f.ball.vz,
    rot = f.ball.rot, arc = f.ball.arc,
    owner = f.ball.ownerIdx and f.players[f.ball.ownerIdx] or nil,
  }
  return {
    static = match.static,
    teams = match.teams,
    score = match.score,
    ball = b,
    players = f.players,
    net = f.net or match.net,
    phase = "replay",
    humans = 0,
    ctrl = nil,
    powerupsEnabled = false,
    devDebug = false,
    confettiSeq = match.confettiSeq,
    _confettiSeq = match._confettiSeq,
    _confetti = match._confetti,
  }
end

function Replay:progress()
  if not self.active or not self.clip or #self.clip == 0 then return 0 end
  return self.playIdx / #self.clip
end

return Replay
