package.path = "./?.lua;./?/init.lua;" .. package.path
local Match=require("src.gameplay.match.match"); local Teams=require("src.data.nations").all()
math.randomseed(7)
local goals,matches,bad=0,0,0
local shots=0
for n=1,24 do
  local a,b=Teams[(n%8)+1],Teams[((n*3+1)%8)+1]; if a==b then b=Teams[(n%8)+1 % 8 + 1] end
  local m=Match.new(a,b,{humans=0,half=60,knockout=true,kickoff=(n%2)+1})
  local t=0
  while m.phase~="over" and t<600 do
    m:update(1/60,{}); t=t+1/60
    local bl=m.ball
    if bl.x~=bl.x or bl.y~=bl.y then bad=bad+1 break end
    if bl.y<-1 or bl.y>Match.H+1 or bl.x<-Match.GOAL_D-1 or bl.x>Match.W+Match.GOAL_D+1 then bad=bad+1 print("ball out",bl.x,bl.y,m.phase) break end
    for _,p in ipairs(m.players) do if p.x~=p.x or p.x<0 or p.x>Match.W or p.y<0 or p.y>Match.H then bad=bad+1 print("player out",p.x,p.y,p.state) break end end
  end
  matches=matches+1; goals=goals+m.score[1]+m.score[2]
  if n<=8 then print(a.short,m.score[1],m.score[2],b.short,("t=%.0fs period %d"):format(t,m.period)) end
end
print("matches",matches,"avg goals",goals/matches,"problems",bad)
