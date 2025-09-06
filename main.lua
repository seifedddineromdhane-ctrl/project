-- Enhanced Deltarune-style Combat with Better Transition and Attacks

local BOARD = { x = 0, y = 0, w = 220, h = 220 }
local PLAYER = { x = 0, y = 0, w = 16, h = 16, speed = 180, hp = 100, hpMax = 100, iFrames = 0, iDur = 0.9 }
local soulImg, attacksImg, attackQuads = nil, nil, {}
local attacks = {}
local afterimages = {}
local time, spawnTimer, spawnInterval = 0, 0, 1.0 -- Reduced from 1.5 to 1.0 for faster attacks
local gameOver, paused, transitionActive = false, false, true
local fontSmall, fontLarge
local isFullscreen = false

-- Camera / close-up
local cam = { x = 0, y = 0, scale = 1, targetScale = 1, timer = 0 }

-- Shake effect
local shake = { t = 0, dur = 0, mag = 0 }

-- Config
local ATT_SPR_W, ATT_SPR_H = 48, 48
local ATT_FRAMES = 10
local HITBOX_SIZE = 12

-- Enhanced transition variables - Reduced afterimages and faster transition
local transition = { 
  t = 0, 
  dur = 1.2,  -- Reduced from 2.0 to 1.2 for faster transition
  done = false, 
  afterimages = {},
  maxAfterimages = 8,  -- Reduced from 15 to 8
  spawnRate = 0.05  -- Reduced from 0.03 to 0.05 to spawn fewer afterimages
}

-- Attack patterns
local attackPatterns = {
  "bones_horizontal",
  "bones_vertical", 
  "circles",
  "spiral",
  "cross"
}
local currentPattern = 1
local patternTimer = 0

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local function updateBoardPosition()
  BOARD.x = love.graphics.getWidth()/2 - BOARD.w/2
  BOARD.y = love.graphics.getHeight()/2 - BOARD.h/2
end

local function resetGame()
  attacks = {}
  afterimages = {}
  time, spawnTimer, spawnInterval = 0, 0, 1.0 -- Also updated here
  gameOver, paused, transitionActive = false, false, true
  PLAYER.hp = PLAYER.hpMax
  PLAYER.iFrames = 0
  updateBoardPosition()
  PLAYER.x = BOARD.x + BOARD.w/2 - PLAYER.w/2
  PLAYER.y = BOARD.y + BOARD.h/2 - PLAYER.h/2
  cam.scale = 1; cam.targetScale = 1; cam.timer = 0
  transition.t = 0; transition.done = false; transition.afterimages = {}
  currentPattern = 1
  patternTimer = 0
end

local function loadAssets()
  if love.filesystem.getInfo('assets/attacks.png') then
    attacksImg = love.graphics.newImage('assets/attacks.png')
    attacksImg:setFilter('nearest','nearest')
    attackQuads = {}
    for i=0,ATT_FRAMES-1 do
      attackQuads[i+1] = love.graphics.newQuad(i*ATT_SPR_W,0,ATT_SPR_W,ATT_SPR_H,attacksImg:getDimensions())
    end
  end
  if love.filesystem.getInfo('assets/soul.png') then
    soulImg = love.graphics.newImage('assets/soul.png')
    soulImg:setFilter('nearest','nearest')
  end
end

-- Utility functions
local function dist(x1,y1,x2,y2) return math.sqrt((x2-x1)^2 + (y2-y1)^2) end

local function checkCollision(ax, ay, aw, ah, bx, by, bw, bh)
  return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

local function damagePlayer(amount)
  if PLAYER.iFrames <= 0 then
    PLAYER.hp = math.max(0, PLAYER.hp - amount)
    PLAYER.iFrames = PLAYER.iDur
    shake.t = 0.3; shake.dur = 0.3; shake.mag = 8
    if PLAYER.hp <= 0 then gameOver = true end
  end
end

-- Attack creation functions with increased speeds and player tracking
local function createBoneHorizontal(targetY, speed, fromLeft)
  local x = fromLeft and (BOARD.x - 20) or (BOARD.x + BOARD.w + 20)
  return {
    type = "bone",
    x = x, y = targetY, w = 60, h = 8,
    vx = fromLeft and speed * 1.5 or -speed * 1.5, -- Increased speed by 50%
    vy = 0,
    life = 5,
    targetY = targetY -- Store the target Y position
  }
end

local function createBoneVertical(targetX, speed, fromTop)
  local y = fromTop and (BOARD.y - 20) or (BOARD.y + BOARD.h + 20)
  return {
    type = "bone",
    x = targetX, y = y, w = 8, h = 60,
    vx = 0, vy = fromTop and speed * 1.5 or -speed * 1.5, -- Increased speed by 50%
    life = 5,
    targetX = targetX -- Store the target X position
  }
end

local function createCircle(x, y, radius, speed)
  return {
    type = "circle",
    x = x, y = y, w = radius*2, h = radius*2,
    vx = (math.random()-0.5)*speed*3, -- Increased speed by 50%
    vy = (math.random()-0.5)*speed*3, -- Increased speed by 50%
    radius = radius,
    life = 8,
    bounce = true
  }
end

local function createSpiral(centerX, centerY, angle, distance, speed)
  local x = centerX + math.cos(angle) * distance
  local y = centerY + math.sin(angle) * distance
  return {
    type = "spiral",
    x = x, y = y, w = 12, h = 12,
    vx = math.cos(angle + math.pi/2) * speed * 1.5, -- Increased speed by 50%
    vy = math.sin(angle + math.pi/2) * speed * 1.5, -- Increased speed by 50%
    angle = angle,
    life = 6
  }
end

-- Attack pattern functions with player tracking
local function spawnBonesHorizontal()
  -- Track player's Y position when spawned
  local targetY = PLAYER.y + PLAYER.h/2
  local fromLeft = math.random() > 0.5
  table.insert(attacks, createBoneHorizontal(targetY, 40 + math.random(40), fromLeft))
end

local function spawnBonesVertical()
  -- Track player's X position when spawned
  local targetX = PLAYER.x + PLAYER.w/2
  local fromTop = math.random() > 0.5
  table.insert(attacks, createBoneVertical(targetX, 40 + math.random(40), fromTop))
end

local function spawnCircles()
  local x = BOARD.x + math.random(20, BOARD.w - 20)
  local y = BOARD.y + math.random(20, BOARD.h - 20)
  table.insert(attacks, createCircle(x, y, 8 + math.random(6), 50 + math.random(30)))
end

local function spawnSpiral()
  local centerX, centerY = BOARD.x + BOARD.w/2, BOARD.y + BOARD.h/2
  for i = 0, 3 do
    local angle = time * 2 + i * math.pi/2
    table.insert(attacks, createSpiral(centerX, centerY, angle, 40, 60))
  end
end

local function spawnCross()
  -- Track player's position for cross attack
  local targetY = PLAYER.y + PLAYER.h/2
  local targetX = PLAYER.x + PLAYER.w/2
  
  -- Horizontal beam
  table.insert(attacks, createBoneHorizontal(targetY, 100, true))
  table.insert(attacks, createBoneHorizontal(targetY, 100, false))
  -- Vertical beam  
  table.insert(attacks, createBoneVertical(targetX, 100, true))
  table.insert(attacks, createBoneVertical(targetX, 100, false))
end

function love.load()
  love.window.setTitle('Enhanced Deltarune Combat')
  love.graphics.setDefaultFilter('nearest','nearest')
  fontSmall = love.graphics.newFont(12)
  fontLarge = love.graphics.newFont(22)
  loadAssets()
  resetGame()
end

function love.keypressed(key)
  if key == 'escape' then love.event.quit() end
  if key == 'p' then paused = not paused end
  if key == 'r' then resetGame() end
  if key == "f11" then
    isFullscreen = not isFullscreen
    love.window.setFullscreen(isFullscreen)
    updateBoardPosition()
    -- Reposition player to center of new board position
    if not transitionActive then
      PLAYER.x = BOARD.x + BOARD.w/2 - PLAYER.w/2
      PLAYER.y = BOARD.y + BOARD.h/2 - PLAYER.h/2
    end
  end
end

function love.update(dt)
  if paused or gameOver then return end

  -- Enhanced transition with fewer afterimages and faster
  if transitionActive then
    transition.t = transition.t + dt
    
    -- Spawn afterimages less frequently
    if transition.t > 0.2 then -- Start spawning after 0.2s
      if math.random() < transition.spawnRate / dt then
        if #transition.afterimages < transition.maxAfterimages then
          table.insert(transition.afterimages, { 
            t = transition.t,
            scale = 0.7 + math.random() * 0.6,
            rotation = math.random() * math.pi * 2,
            opacity = 0.8 + math.random() * 0.2
          })
        end
      end
    end
    
    -- Update afterimage opacities based on age
    for i = #transition.afterimages, 1, -1 do
      local ai = transition.afterimages[i]
      local age = transition.t - ai.t
      ai.opacity = math.max(0, ai.opacity - age * 2.0) -- Faster fade out
      if ai.opacity <= 0 then
        table.remove(transition.afterimages, i)
      end
    end
    
    if transition.t >= transition.dur and not transition.done then
      transition.done = true
      transitionActive = false
    end
    return
  end

  time = time + dt
  patternTimer = patternTimer + dt
  
  -- Shake update
  if shake.t > 0 then
    shake.t = shake.t - dt
    if shake.t <= 0 then shake.mag = 0 end
  end

  if PLAYER.iFrames > 0 then PLAYER.iFrames = math.max(0, PLAYER.iFrames - dt) end

  -- Player movement
  local dx, dy = 0,0
  if love.keyboard.isDown('left','a') then dx = dx - 1 end
  if love.keyboard.isDown('right','d') then dx = dx + 1 end
  if love.keyboard.isDown('up','w') then dy = dy - 1 end
  if love.keyboard.isDown('down','s') then dy = dy + 1 end
  if dx ~= 0 and dy ~= 0 then local inv = 1/math.sqrt(2); dx,dy = dx*inv, dy*inv end
  PLAYER.x = clamp(PLAYER.x + dx * PLAYER.speed * dt, BOARD.x, BOARD.x + BOARD.w - PLAYER.w)
  PLAYER.y = clamp(PLAYER.y + dy * PLAYER.speed * dt, BOARD.y, BOARD.y + BOARD.h - PLAYER.h)

  -- Attack spawning with different patterns
  spawnTimer = spawnTimer + dt
  if spawnTimer >= spawnInterval then
    spawnTimer = 0
    
    local pattern = attackPatterns[currentPattern]
    if pattern == "bones_horizontal" then
      spawnBonesHorizontal()
    elseif pattern == "bones_vertical" then
      spawnBonesVertical()
    elseif pattern == "circles" then
      spawnCircles()
    elseif pattern == "spiral" then
      spawnSpiral()
    elseif pattern == "cross" then
      spawnCross()
    end
    
    -- Change pattern every 8 seconds
    if patternTimer >= 8 then
      patternTimer = 0
      currentPattern = (currentPattern % #attackPatterns) + 1
    end
  end

  -- Update attacks (now faster)
  for i = #attacks, 1, -1 do
    local att = attacks[i]
    
    -- For bone attacks, adjust position to track the player's last known position
    if att.type == "bone" then
      if att.targetY then
        -- Horizontal bone - adjust Y position to track target
        local diff = att.targetY - (att.y + att.h/2)
        att.y = att.y + diff * 0.1 * dt * 60 -- Smoothly adjust toward target
      elseif att.targetX then
        -- Vertical bone - adjust X position to track target
        local diff = att.targetX - (att.x + att.w/2)
        att.x = att.x + diff * 0.1 * dt * 60 -- Smoothly adjust toward target
      end
    end
    
    att.x = att.x + att.vx * dt
    att.y = att.y + att.vy * dt
    att.life = att.life - dt
    
    -- Bounce circles off walls
    if att.type == "circle" and att.bounce then
      if att.x <= BOARD.x or att.x + att.w >= BOARD.x + BOARD.w then
        att.vx = -att.vx
        att.x = clamp(att.x, BOARD.x, BOARD.x + BOARD.w - att.w)
      end
      if att.y <= BOARD.y or att.y + att.h >= BOARD.y + BOARD.h then
        att.vy = -att.vy  
        att.y = clamp(att.y, BOARD.y, BOARD.y + BOARD.h - att.h)
      end
    end
    
    -- Update spiral attacks
    if att.type == "spiral" then
      att.angle = att.angle + dt * 3
    end
    
    -- Check collision with player
    if checkCollision(att.x, att.y, att.w, att.h, PLAYER.x, PLAYER.y, PLAYER.w, PLAYER.h) then
      damagePlayer(10)
    end
    
    -- Remove expired attacks
    if att.life <= 0 then
      table.remove(attacks, i)
    end
  end
end

function love.draw()
  love.graphics.clear(0,0,0)
  
  -- Apply shake
  local shakeX, shakeY = 0, 0
  if shake.t > 0 then
    shakeX = (math.random() - 0.5) * shake.mag
    shakeY = (math.random() - 0.5) * shake.mag
  end
  love.graphics.push()
  love.graphics.translate(shakeX, shakeY)

  -- Enhanced transition rendering with fewer afterimages
  if transitionActive then
    local t = clamp(transition.t/transition.dur, 0,1)
    local scale = 0.05 + t * (1 - 0.05)
    local rotation = t * 4*math.pi -- More dramatic rotation
    local cx, cy = BOARD.x + BOARD.w/2, BOARD.y + BOARD.h/2

    -- Draw enhanced afterimages (fewer)
    for _, ai in ipairs(transition.afterimages) do
      local age = transition.t - ai.t
      local fadeOpacity = clamp(ai.opacity * (1 - age/1.5), 0, 1) -- Faster fade
      
      love.graphics.setColor(0, 1, 0, fadeOpacity * 0.6)
      love.graphics.push()
      love.graphics.translate(cx, cy)
      love.graphics.rotate(ai.rotation + rotation * 0.8)
      love.graphics.scale(ai.scale * scale, ai.scale * scale)
      love.graphics.setLineWidth(2)
      love.graphics.rectangle('line', -BOARD.w/2, -BOARD.h/2, BOARD.w, BOARD.h)
      love.graphics.pop()
    end

    -- Draw main transition square
    love.graphics.setColor(0, 1, 0, 0.9)
    love.graphics.push()
    love.graphics.translate(cx, cy)
    love.graphics.rotate(rotation)
    love.graphics.scale(scale, scale)
    love.graphics.setLineWidth(4)
    love.graphics.rectangle('line', -BOARD.w/2, -BOARD.h/2, BOARD.w, BOARD.h)
    love.graphics.pop()
    
    love.graphics.pop()
    return
  end

  -- Draw board
  love.graphics.setColor(0.06, 0.06, 0.06)
  love.graphics.rectangle('fill', BOARD.x, BOARD.y, BOARD.w, BOARD.h)
  love.graphics.setLineWidth(4)
  love.graphics.setColor(0,1,0)
  love.graphics.rectangle('line', BOARD.x, BOARD.y, BOARD.w, BOARD.h)

  -- Draw attacks
  for _, att in ipairs(attacks) do
    local isWarning = (att.currentTime or 0) < (att.warningTime or 0)
    local alpha = 1.0
    
    -- Warning phase visual effects
    if isWarning then
      -- Flash effect during warning
      alpha = 0.3 + 0.4 * math.sin((att.currentTime or 0) * 15)
    end
    
    -- All attacks are white with different shapes
    if att.type == "bone" then
      love.graphics.setColor(1, 1, 1, alpha)
      love.graphics.rectangle('fill', att.x, att.y, att.w, att.h)
      if not isWarning then
        love.graphics.setColor(0.8, 0.8, 0.8, alpha)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle('line', att.x, att.y, att.w, att.h)
      end
    elseif att.type == "circle" then
      love.graphics.setColor(1, 1, 1, alpha)
      love.graphics.circle('fill', att.x + (att.radius or att.w/2), att.y + (att.radius or att.h/2), att.radius or att.w/2)
      if not isWarning then
        love.graphics.setColor(0.8, 0.8, 0.8, alpha)
        love.graphics.setLineWidth(1)
        love.graphics.circle('line', att.x + (att.radius or att.w/2), att.y + (att.radius or att.h/2), att.radius or att.w/2)
      end
    elseif att.type == "spiral" then
      love.graphics.setColor(1, 1, 1, alpha)
      love.graphics.push()
      love.graphics.translate(att.x + att.w/2, att.y + att.h/2)
      love.graphics.rotate(att.angle or 0)
      -- Draw as a star/cross shape
      local size = att.w/2
      love.graphics.polygon('fill', 
        -size, -size*0.3, -size*0.3, -size,
        size*0.3, -size, size, -size*0.3,
        size, size*0.3, size*0.3, size,
        -size*0.3, size, -size, size*0.3
      )
      love.graphics.pop()
    elseif att.type == "diamond" then
      love.graphics.setColor(1, 1, 1, alpha)
      love.graphics.push()
      love.graphics.translate(att.x + att.w/2, att.y + att.h/2)
      local size = att.w/2
      love.graphics.polygon('fill', 0, -size, size, 0, 0, size, -size, 0)
      if not isWarning then
        love.graphics.setColor(0.8, 0.8, 0.8, alpha)
        love.graphics.setLineWidth(1)
        love.graphics.polygon('line', 0, -size, size, 0, 0, size, -size, 0)
      end
      love.graphics.pop()
    end
  end

  -- Draw player with invincibility flashing
  local playerVisible = true
  if PLAYER.iFrames > 0 then
    playerVisible = math.floor(time * 15) % 2 == 0
  end
  
  if playerVisible then
    if soulImg then
      love.graphics.setColor(1,1,1)
      love.graphics.draw(soulImg, PLAYER.x, PLAYER.y)
    else
      love.graphics.setColor(1,0.25,0.3)
      love.graphics.rectangle('fill', PLAYER.x, PLAYER.y, PLAYER.w, PLAYER.h)
    end
  end

  -- UI
  love.graphics.setColor(1,1,1)
  love.graphics.setFont(fontSmall)
  love.graphics.print("HP: " .. PLAYER.hp .. "/" .. PLAYER.hpMax, 10, 10)
  love.graphics.print("Pattern: " .. attackPatterns[currentPattern], 10, 30)
  love.graphics.print("R - Restart | P - Pause | F11 - Fullscreen", 10, love.graphics.getHeight() - 50)
  
  if gameOver then
    love.graphics.setColor(1,0,0)
    love.graphics.setFont(fontLarge)
    love.graphics.printf("GAME OVER", 0, love.graphics.getHeight()/2, love.graphics.getWidth(), 'center')
  end
  
  love.graphics.pop()
end