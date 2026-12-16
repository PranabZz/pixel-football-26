-- LAN PvP match sync: two-human Match (team 2 driven by input2), input + snapshot wire formats,
-- malformed data rejected, and a host -> joiner snapshot reproduces the host's positions.
return function(check, Match, Teams)
  local N = require("src.net.netplay")
  local P = require("src.net.protocol")

  -- 1. humans = 2: team 2's controlled player follows input2, team 1 still follows input.
  do
    local m = Match.new(Teams[1], Teams[2], { humans = 2, half = 600 })
    m.phase = "play"
    for _, q in ipairs(m.players) do q.vx, q.vy = 0, 0 end
    m.ball.owner, m.ball.x, m.ball.y = nil, Match.W / 2, Match.H / 2
    local c2 = m:get(2, 9)
    c2.x, c2.y = Match.W / 2 + 40, Match.H / 2
    m.ctrl2, m.lockT2 = c2, 5
    local x0 = c2.x
    for _ = 1, 30 do m:update(1 / 60, {}, { my = 1 }) end
    local c2now = m.ctrl2
    check("netplay: humans=2 gives team 2 its own controlled player that follows input2",
      c2now and c2now.team == 2 and m.ctrl and m.ctrl.team == 1 and c2now.y > Match.H / 2 + 10 and m:isCtrl(c2now)
        and m:isHumanTeam(2) and not Match.new(Teams[1], Teams[2], { humans = 1 }):isHumanTeam(2),
      c2now and ("y=" .. math.floor(c2now.y) .. " x0=" .. x0) or "no ctrl2")
  end

  -- 2. input wire format: round trip, edges kept until consumed, hostile values clamped/dropped.
  do
    local enc = N.encodeInput({ mx = 1, my = -0.5, sprint = true, ctrl = false, shootPressed = true,
      skillDir = { 1, 0 }, shootMode = "curve", junk = {} })
    local t, f = P.decode(P.encode("input", enc))
    local inp = N.decodeInput(f)
    local box = N.newInputBox()
    N.pushInput(box, inp)
    N.pushInput(box, N.decodeInput({ mx = "0", sprint = "T" }))   -- next frame: no press
    local a, b = N.takeInput(box), N.takeInput(box)
    local bad = N.decodeInput({ mx = "99", my = "nan", ["bad key"] = "T", x = "s-bad!", y = "1e300" })
    check("netplay: input round trip keeps presses once, drops hostile values",
      t == "input" and inp.mx == 1 and inp.my == -0.5 and inp.sprint == true and inp.ctrl == nil
        and inp.skillDir and inp.skillDir[1] == 1 and inp.shootMode == "curve"
        and a.shootPressed == true and a.mx == 0 and a.sprint == true and b.shootPressed == nil and b.sprint == true
        and bad.mx == nil and bad.my == nil and bad["bad key"] == nil and bad.x == nil and bad.y == nil)
  end

  -- 3. snapshot: host state -> wire -> joiner display copy; malformed snapshots rejected.
  do
    local host = Match.new(Teams[1], Teams[2], { humans = 2, half = 600 })
    host.phase = "play"
    for i = 1, 120 do host:update(1 / 60, { mx = 1 }, { mx = -1, sprint = true }) end
    host.score[1], host.score[2] = 2, 1
    host:say("GOAL!", 2)
    local f = N.encodeSnapshot(host, { { name = "kick", volume = 0.8, x = 10, y = 20 } })
    local wire = P.encode("snap", f)
    local t, wf = P.decode(wire)
    local view = Match.new(Teams[1], Teams[2], { humans = 1, half = 600 })
    local snap = N.decodeSnapshot(wf, #view.players)
    if snap then N.applySnapshot(view, snap, 2); N.smooth(view, 1) end
    local maxErr = 0
    for i, p in ipairs(view.players) do
      maxErr = math.max(maxErr, math.abs(p.x - host.players[i].x), math.abs(p.y - host.players[i].y))
    end
    local hostCtrl2 = host.ctrl2
    local sameCtrl = hostCtrl2 and view.ctrl == view.players[(function()
      for i, q in ipairs(host.players) do if q == hostCtrl2 then return i end end end)()]
    local broken = {}
    for k, v in pairs(wf) do broken[k] = v end
    broken.p = broken.p:gsub("^[^,]+", "x")
    local short = { h = wf.h, p = wf.p:match("^[^;]+") }
    check("netplay: snapshot fits one message and reproduces host positions, score, banner, sound, joiner ctrl",
      t == "snap" and #wire < P.MAX_LEN and snap ~= nil and maxErr <= 0.06
        and view.score[1] == 2 and view.score[2] == 1 and view.banner and view.banner.text == "GOAL!"
        and view.audioEvents[#view.audioEvents].name == "kick" and sameCtrl,
      ("bytes=%d err=%.3f"):format(#wire, maxErr))
    check("netplay: malformed snapshots are dropped (bad number, wrong player count)",
      N.decodeSnapshot(broken, #view.players) == nil and N.decodeSnapshot(short, #view.players) == nil
        and N.decodeSnapshot({ h = "x" }, #view.players) == nil)
  end
end
