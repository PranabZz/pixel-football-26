-- src/audio/commentary_worker.lua — Asynchronous background LÖVE thread for ElevenLabs TTS.
-- Keeps API keys out of source code, process args & logs (passes xi-api-key via curl stdin -K -).
-- Never blocks the main 60fps game loop; writes MP3 atomically to disk cache.
local inChan  = love.thread.getChannel("commentary_in")
local outChan = love.thread.getChannel("commentary_out")

local function jsonEscape(s)
  return (tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", " "):gsub("\r", " "))
end

while true do
  local job = inChan:demand()
  if not job or job.quit then break end

  local ok = false
  local errMsg = nil
  local tmpPath = job.outPath .. ".tmp"
  local url = job.proxyUrl
  if not url or url == "" then
    url = ("https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128"):format(job.voiceId)
  end

  local modelId = job.modelId or "eleven_v3"
  local stability = tonumber(job.stability) or 0.5
  local payload
  if modelId == "eleven_v3" then
    -- Eleven v3 accepts discrete stability (0.0 Creative / 0.5 Natural / 1.0 Robust) & native audio tags
    local v3Stab = (stability < 0.25) and 0.0 or ((stability > 0.75) and 1.0 or 0.5)
    payload = ('{"text":"%s","model_id":"eleven_v3","voice_settings":{"stability":%.1f}}'):format(
      jsonEscape(job.ttsText or job.text), v3Stab)
  else
    -- Non-v3 models: strip any [tags] defensively so they are NEVER spoken aloud
    local clean = tostring(job.text or ""):gsub("%b[]", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local style = tonumber(job.style) or 0.55
    payload = ('{"text":"%s","model_id":"%s","voice_settings":{"stability":%.2f,"similarity_boost":0.78,"style":%.2f,"use_speaker_boost":true}}'):format(
      jsonEscape(clean), jsonEscape(modelId), stability, style)
  end

  -- Pass headers & URL via curl stdin config (-K -) so API key NEVER appears in `ps` or logs!
  local cmd = ('curl -sS --max-time 6 -f -K - -o "%s" 2>/dev/null'):format(tmpPath:gsub('"', '\\"'))
  local pipe = io.popen(cmd, "w")
  if pipe then
    pipe:write(('url = "%s"\n'):format(url))
    pipe:write('request = "POST"\n')
    pipe:write('header = "Content-Type: application/json"\n')
    pipe:write('header = "Accept: audio/mpeg"\n')
    if job.apiKey and job.apiKey ~= "" then
      pipe:write(('header = "xi-api-key: %s"\n'):format(job.apiKey:gsub('"', '')))
    end
    pipe:write(('data-raw = "%s"\n'):format(payload:gsub('\\', '\\\\'):gsub('"', '\\"')))
    local closed = pipe:close()
    -- Verify non-empty MP3 file was written
    local f = io.open(tmpPath, "rb")
    if f then
      local size = f:seek("end") or 0
      f:close()
      if size > 512 then
        os.remove(job.outPath)
        os.rename(tmpPath, job.outPath)
        ok = true
      else
        os.remove(tmpPath)
        errMsg = "empty_audio"
      end
    else
      errMsg = closed and "no_file" or "curl_failed"
    end
  else
    errMsg = "popen_unavailable"
  end

  outChan:push({ id = job.id, ok = ok, path = job.outPath, relPath = job.relPath, err = errMsg })
end
