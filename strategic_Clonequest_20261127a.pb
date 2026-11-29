EnableExplicit

; --- Constants ---
; --- Constants ---
#MAX_MAP_W = 160
#MAX_MAP_H = 120
#MAX_MAP_SIZE = #MAX_MAP_W * #MAX_MAP_H
#TILE_PX = 20
#RULER_PX = 24 ; Top & left coordinate ruler border in pixels

#VIEW_W = 48 ; Visible map viewport in tiles (960 px)
#VIEW_H = 36 ; Visible map viewport in tiles (720 px)
#SIDEBAR_W = 264

Enumeration Difficulty
  #DIFF_EASY   = 0
  #DIFF_NORMAL = 1
  #DIFF_HARD   = 2
  #DIFF_BRUTAL = 3
EndEnumeration


Enumeration Terrain
  #TERRAIN_WATER = 0
  #TERRAIN_LAND  = 1
EndEnumeration

Enumeration FogState
  #FOG_UNEXPLORED = 0
  #FOG_SEEN       = 1
  #FOG_VISIBLE    = 2
EndEnumeration

Enumeration Owner
  #OWNER_NEUTRAL = 0
  #OWNER_PLAYER  = 1
  #OWNER_AI      = 2
EndEnumeration

Enumeration UnitType
  #UNIT_ARMY       = 1
  #UNIT_FIGHTER    = 2
  #UNIT_BOMBER     = 3
  #UNIT_TRANSPORT  = 4
  #UNIT_DESTROYER  = 5
  #UNIT_SUBMARINE  = 6
  #UNIT_CARRIER    = 7
  #UNIT_BATTLESHIP = 8
  #UNIT_NAVALSEADRONE = 9
EndEnumeration

Enumeration SFX
  #SFX_MOVE    = 0
  #SFX_HIT     = 1
  #SFX_EXPLODE = 2
  #SFX_CAPTURE = 3
  #SFX_BUILD   = 4
  #SFX_TURN    = 5
  #SFX_VICTORY = 6
  #SFX_DEFEAT  = 7
EndEnumeration


; --- Structures ---
Structure City
  x.i
  y.i
  owner.i
  prodType.i
  prodProgress.i
EndStructure

Structure Unit
  id.i
  owner.i
  type.i
  x.i
  y.i
  movesLeft.i
  maxMoves.i
  hp.i
  attack.i
  fuel.i
  maxFuel.i
  cargo.i
  transportID.i ; 0 = not embarked, > 0 = ID of Transport (Armies) or Carrier (Fighters)
  gotoX.i       ; -1 = no active Go-To order
  gotoY.i       ; -1 = no active Go-To order
  sentry.b
  active.b
EndStructure


Structure GhostUnit
  type.i
  x.i
  y.i
  turnSeen.i
EndStructure


; --- Dynamic Map & Difficulty Globals ---
Global MapW.i = 128
Global MapH.i = 96
Global MapSize.i = 128 * 96
Global GameDifficulty.i = #DIFF_NORMAL

Global version.s = "Strategic_CloneQuest_v20261127a"
Global Dim MapTerrain.b(#MAX_MAP_SIZE - 1)
Global Dim MapCityID.w(#MAX_MAP_SIZE - 1)
Global Dim FogPlayer.b(#MAX_MAP_SIZE - 1)
Global Dim FogAI.b(#MAX_MAP_SIZE - 1)
Global Dim MapShade.b(#MAX_MAP_SIZE - 1)
Global Dim DistGrid.i(#MAX_MAP_SIZE - 1)
Global Dim BFSQueue.i(#MAX_MAP_SIZE - 1)

Global Dim UnitSprites.i(9, 2) ; (UnitType 1..9, FactionStyle: 0=Player, 1=AI, 2=Ghost)
Global Dim MapShade.b(MapSize - 1) ; Bitmask: 1=N water, 2=S water, 4=W water, 8=E water, 16=Shallow/Highland
Global StratClone_InputFile.s


Global NewList Cities.City()
Global NewList Units.Unit()
Global NewList GhostUnits.GhostUnit()

Global Dim UnitsDescription.s(9)
UnitsDescription(1) = "Army" : UnitsDescription(2) = "Fighter" : UnitsDescription(3) = "Bomber" : UnitsDescription(4) = "Transport"
UnitsDescription(5) = "Destroyer" : UnitsDescription(6) = "Submarine" : UnitsDescription(7) = "Carrier" : UnitsDescription(8) = "Battleship"
UnitsDescription(9) = "NavalSeaDrone"

Global NextUnitID.i = 1
Global SelectedUnitID.i = -1
Global TurnNumber.i = 1
Global CamX.i = 0
Global CamY.i = 0
Global LastBattleMsg.s = "Game started. Move units or press SPACE to end turn."
Global HoverX.i = -1
Global HoverY.i = -1
Global GameOver.b = #False
Global Mnowdate1.s = FormatDate("%yyyy%mm%dd%hh%ii%ss", Date())
Global LogfilePath.s = GetUserDirectory(#PB_Directory_Desktop) + version + "_" + MnowDate1 + ".log"
Global SavefilePath.s = GetUserDirectory(#PB_Directory_Desktop) + version + "_" + MnowDate1 + ".sav"

Global SelectedCityIdx.i = -1


Global Dim CityDiscovered.b(255) ; Tracks whether Player has discovered each city index
Global Dim GameSounds.i(7)
Global SoundAvailable.b = #False
Global SoundEnabled.b = #True
Global MapCheat_Flag.b = #False


Declare DrawGame(mainCanvas.i, miniCanvas.i)
Declare UpdateSidebar()
Declare.i MaxVal(a.i, b.i)
Declare.i Clamp(val.i, minVal.i, maxVal.i)
Declare.i GetBuildCost(type.i, owner.i = #OWNER_PLAYER)


Macro Idx(x, y)
  ((y) * MapW + (x))
EndMacro

Procedure.b InBounds(x.i, y.i)
  If x >= 0 And x < MapW And y >= 0 And y < MapH
    ProcedureReturn #True
  EndIf
  ProcedureReturn #False
EndProcedure

Procedure CenterCameraOn(tx.i, ty.i)
  CamX = Clamp(tx - #VIEW_W / 2, 0, MaxVal(0, MapW - #VIEW_W))
  CamY = Clamp(ty - #VIEW_H / 2, 0, MaxVal(0, MapH - #VIEW_H))
EndProcedure

Procedure ScrollCamera(dx.i, dy.i)
  CamX = Clamp(CamX + dx, 0, MaxVal(0, MapW - #VIEW_W))
  CamY = Clamp(CamY + dy, 0, MaxVal(0, MapH - #VIEW_H))
EndProcedure


Procedure.s GetDifficultyName(diff.i)
  Select diff
    Case #DIFF_EASY   : ProcedureReturn "Cadet (Easy)"
    Case #DIFF_NORMAL : ProcedureReturn "Commander (Normal)"
    Case #DIFF_HARD   : ProcedureReturn "Admiral (Hard)"
    Case #DIFF_BRUTAL : ProcedureReturn "Grand Marshal (Brutal)"
  EndSelect
  ProcedureReturn "Commander (Normal)"
EndProcedure


; --- Helper Macros & Procedures ---

Procedure.i Clamp(val.i, minVal.i, maxVal.i)
  If val < minVal : ProcedureReturn minVal : EndIf
  If val > maxVal : ProcedureReturn maxVal : EndIf
  ProcedureReturn val
EndProcedure

Procedure.i MaxVal(a.i, b.i)
  If a > b : ProcedureReturn a : EndIf
  ProcedureReturn b
EndProcedure


Procedure.s GetUnitName(type.i)
  Select type
    Case #UNIT_ARMY       : ProcedureReturn "Army"
    Case #UNIT_FIGHTER    : ProcedureReturn "Fighter"
    Case #UNIT_BOMBER     : ProcedureReturn "Bomber"
    Case #UNIT_TRANSPORT  : ProcedureReturn "Transport"
    Case #UNIT_DESTROYER  : ProcedureReturn "Destroyer"
    Case #UNIT_SUBMARINE  : ProcedureReturn "Submarine"
    Case #UNIT_CARRIER    : ProcedureReturn "Carrier"
    Case #UNIT_BATTLESHIP : ProcedureReturn "Battleship"
    Case #UNIT_NAVALSEADRONE : ProcedureReturn "NavalSeaDrone"
  EndSelect
  ProcedureReturn "Unknown"
EndProcedure

Procedure.s GetOwnerName(owner.i)
  Select owner
    Case #OWNER_NEUTRAL : ProcedureReturn "Neutral"
    Case #OWNER_PLAYER  : ProcedureReturn "Player"
    Case #OWNER_AI      : ProcedureReturn "AI"
  EndSelect
  ProcedureReturn "Unknown"
EndProcedure

Procedure WriteGameLog(category.s, msg.s)
  Protected f.i = OpenFile(#PB_Any, LogFilePath, #PB_File_Append | #PB_File_SharedRead)
  If f
    WriteStringN(f, "[Turn " + RSet(Str(TurnNumber), 3, "0") + " | " + FormatDate("%hh:%ii:%ss", Date()) + "] [" + category + "] " + msg)
    CloseFile(f)
  EndIf
EndProcedure


Procedure.i CreateSynthWav(durationMs.i, freqStart.f, freqEnd.f, waveType.i, volume.f = 0.35)
  ; waveType: 0=Square, 1=Noise/Explosion, 2=Two-Tone Arpeggio, 3=Three-Note Fanfare
  Protected sampleRate.i = 22050
  Protected numSamples.i = (sampleRate * durationMs) / 1000
  Protected dataBytes.i = numSamples * 2
  Protected totalBytes.i = 44 + dataBytes
  Protected *buf = AllocateMemory(totalBytes)
  If Not *buf : ProcedureReturn 0 : EndIf
  
  ; Write standard 44-byte RIFF/WAVE PCM header
  PokeS(*buf, "RIFF", 4, #PB_Ascii | #PB_String_NoZero)
  PokeL(*buf + 4, 36 + dataBytes)
  PokeS(*buf + 8, "WAVE", 4, #PB_Ascii | #PB_String_NoZero)
  PokeS(*buf + 12, "fmt ", 4, #PB_Ascii | #PB_String_NoZero)
  PokeL(*buf + 16, 16)         ; PCM chunk size
  PokeW(*buf + 20, 1)          ; Format = 1 (PCM)
  PokeW(*buf + 22, 1)          ; Channels = 1 (Mono)
  PokeL(*buf + 24, sampleRate) ; Sample rate
  PokeL(*buf + 28, sampleRate * 2) ; Byte rate
  PokeW(*buf + 32, 2)          ; Block align
  PokeW(*buf + 34, 16)         ; Bits per sample
  PokeS(*buf + 36, "data", 4, #PB_Ascii | #PB_String_NoZero)
  PokeL(*buf + 40, dataBytes)
  
  Protected i.i, t.f, freq.f, phase.f = 0.0, env.f, raw.f, sampleVal.w, lastNoise.f = 0.0
  For i = 0 To numSamples - 1
    t = i / numSamples
    env = 1.0 - t ; Linear decay envelope
    
    Select waveType
      Case 0 ; Crisp Retro Square-Wave Blip / Sweep
        freq = freqStart + (freqEnd - freqStart) * t
        phase + (2.0 * #PI * freq) / sampleRate
        If Sin(phase) >= 0.0 : raw = 1.0 : Else : raw = -1.0 : EndIf
        
      Case 1 ; Low-Pass Filtered Explosion Noise
        If (i % 3) = 0 : lastNoise = (Random(2000) - 1000) / 1000.0 : EndIf
        raw = lastNoise
        env = Pow(1.0 - t, 1.4)
        
      Case 2 ; Two-Note Turn Chime (A4 -> E5)
        If t < 0.45 : freq = freqStart : Else : freq = freqEnd : EndIf
        phase + (2.0 * #PI * freq) / sampleRate
        If Sin(phase) >= 0.0 : raw = 0.8 : Else : raw = -0.8 : EndIf
        
      Case 3 ; Three-Note Capture / Victory Fanfare
        If t < 0.30
          freq = freqStart
        ElseIf t < 0.60
          freq = (freqStart + freqEnd) * 0.5
        Else
          freq = freqEnd
        EndIf
        phase + (2.0 * #PI * freq) / sampleRate
        If Sin(phase) >= 0.0 : raw = 0.85 : Else : raw = -0.85 : EndIf
    EndSelect
    
    sampleVal = Int(Clamp(Int(raw * env * volume * 32767.0), -32767, 32767))
    PokeW(*buf + 44 + i * 2, sampleVal)
  Next
  
  Protected snd.i = CatchSound(#PB_Any, *buf, totalBytes)
  FreeMemory(*buf)
  ProcedureReturn snd
EndProcedure

Procedure InitGameSounds()
  If InitSound()
    SoundAvailable = #True
    GameSounds(#SFX_MOVE)    = CreateSynthWav(45,  260.0, 340.0, 0, 0.18) ; Soft step blip
    GameSounds(#SFX_HIT)     = CreateSynthWav(140, 320.0, 110.0, 0, 0.35) ; Downward laser/shell impact
    GameSounds(#SFX_EXPLODE) = CreateSynthWav(340, 120.0,  40.0, 1, 0.45) ; Rumbling explosion
    GameSounds(#SFX_CAPTURE) = CreateSynthWav(360, 440.0, 660.0, 3, 0.35) ; Rising 3-note capture chime
    GameSounds(#SFX_BUILD)   = CreateSynthWav(180, 523.0, 784.0, 2, 0.25) ; Two-note production chime
    GameSounds(#SFX_TURN)    = CreateSynthWav(210, 440.0, 587.0, 2, 0.22) ; New turn chime
    GameSounds(#SFX_VICTORY) = CreateSynthWav(650, 523.0, 1046.0, 3, 0.40); Victory fanfare
    GameSounds(#SFX_DEFEAT)  = CreateSynthWav(550, 392.0, 196.0, 3, 0.35) ; Falling defeat fanfare
  EndIf
EndProcedure

Procedure PlaySFX(sfxID.i)
  If SoundAvailable And SoundEnabled And sfxID >= 0 And sfxID <= 7
    If IsSound(GameSounds(sfxID))
      PlaySound(GameSounds(sfxID))
    EndIf
  EndIf
EndProcedure



Procedure WriteCityAndUnitsInfoToLogFile()
  Protected f.i = OpenFile(#PB_Any, LogFilePath, #PB_File_Append | #PB_File_SharedRead)
  
  If f
    WriteStringN(f, #CRLF$ + "Cities List (Player):" + #CRLF$) 
    ForEach Cities()
      If Cities()\owner = #OWNER_PLAYER
        WriteStringN(f,"City#" + " at [" + Str(Cities()\x) + "," + Str(Cities()\y) + "] " +" Owner = " + "Player")
      EndIf
    Next
    ;WriteStringN(f, #CRLF$)
    WriteStringN(f, #CRLF$ + "Cities List (AI):" + #CRLF$) 
    ForEach Cities()
      If Cities()\owner = #OWNER_AI
        WriteStringN(f,"City#" + " at [" + Str(Cities()\x) + "," + Str(Cities()\y) + "] " + " Owner = " + "AI")
      EndIf
    Next
    ;WriteStringN(f, #CRLF$)
    WriteStringN(f, #CRLF$ + "Cities List (Neutral):" + #CRLF$) 
    ForEach Cities()
      If Cities()\owner = #OWNER_NEUTRAL
        WriteStringN(f, "City#" + " at [" + Str(Cities()\x) + "," + Str(Cities()\y) + "] " + " Owner = " + "Neutral")
      EndIf
    Next    
    WriteStringN(f, #CRLF$)
    
    WriteStringN(f, "Units List Information (Player):" + #CRLF$) 
    ForEach Units()
      If Units()\Owner = #OWNER_PLAYER
        WriteStringN(f, "Unit #" + Str(Units()\id) + " at [" + Str(units()\x) + "," + Str(Units()\y) + "] " + " UnitType = " + UnitsDescription(Units()\type) + " Owner = Player")
      EndIf
    Next
    WriteStringN(f, #CRLF$)
    WriteStringN(f, "Units List Information (AI):" + #CRLF$) 
    ForEach Units()
      If Units()\Owner = #OWNER_AI
        WriteStringN(f, "Unit #" + Str(Units()\id) + " at [" + Str(units()\x) + "," + Str(Units()\y) + "] " + " UnitType = " + UnitsDescription(Units()\type) + " Owner = AI")
      EndIf
    Next
    
    
    CloseFile(f)
  EndIf
EndProcedure


Procedure.s GetUnitLetter(type.i)
  Select type
    Case #UNIT_ARMY       : ProcedureReturn "A"
    Case #UNIT_FIGHTER    : ProcedureReturn "F"
    Case #UNIT_BOMBER     : ProcedureReturn "O" ; Bomber (O for Ordnance so B = Battleship)
    Case #UNIT_TRANSPORT  : ProcedureReturn "T"
    Case #UNIT_DESTROYER  : ProcedureReturn "D"
    Case #UNIT_SUBMARINE  : ProcedureReturn "S"
    Case #UNIT_CARRIER    : ProcedureReturn "C"
    Case #UNIT_BATTLESHIP : ProcedureReturn "B"
    Case #UNIT_NAVALSEADRONE : ProcedureReturn "N"
  EndSelect
  ProcedureReturn "?"
EndProcedure

Procedure.b IsNavalUnit(type.i)
  If type = #UNIT_TRANSPORT Or type = #UNIT_DESTROYER Or type = #UNIT_SUBMARINE Or type = #UNIT_CARRIER Or type = #UNIT_BATTLESHIP Or type = #UNIT_NAVALSEADRONE
    ProcedureReturn #True
  EndIf
  ProcedureReturn #False
EndProcedure

Procedure.b IsAirUnit(type.i)
  If type = #UNIT_FIGHTER Or type = #UNIT_BOMBER
    ProcedureReturn #True
  EndIf
  ProcedureReturn #False
EndProcedure



; --- Unit Spawning & Stealth Detection ---
Procedure SpawnUnit(owner.i, type.i, x.i, y.i)
  AddElement(Units())
  Units()\id = NextUnitID : NextUnitID + 1
  Units()\owner = owner
  Units()\type = type
  Units()\x = x
  Units()\y = y
  Units()\transportID = 0
  Units()\cargo = 0
  Units()\gotoX = -1
  Units()\gotoY = -1
  Units()\sentry = #False
  Units()\active = #True
  
  Select type
    Case #UNIT_ARMY
      Units()\maxMoves = 1 : Units()\hp = 1 : Units()\attack = 1 : Units()\maxFuel = -1
    Case #UNIT_FIGHTER
      Units()\maxMoves = 8 : Units()\hp = 1 : Units()\attack = 1 : Units()\maxFuel = 16
    Case #UNIT_BOMBER
      Units()\maxMoves = 6 : Units()\hp = 2 : Units()\attack = 2 : Units()\maxFuel = 24
    Case #UNIT_TRANSPORT
      Units()\maxMoves = 2 : Units()\hp = 3 : Units()\attack = 0 : Units()\maxFuel = -1
    Case #UNIT_DESTROYER
      Units()\maxMoves = 3 : Units()\hp = 3 : Units()\attack = 1 : Units()\maxFuel = -1
    Case #UNIT_SUBMARINE
      Units()\maxMoves = 3 : Units()\hp = 2 : Units()\attack = 3 : Units()\maxFuel = -1
    Case #UNIT_CARRIER
      Units()\maxMoves = 2 : Units()\hp = 6 : Units()\attack = 1 : Units()\maxFuel = -1
    Case #UNIT_BATTLESHIP
      Units()\maxMoves = 2 : Units()\hp = 8 : Units()\attack = 2 : Units()\maxFuel = -1
    Case #UNIT_NAVALSEADRONE
      Units()\maxMoves = 6 : Units()\hp = 4 : Units()\attack = 2 : Units()\maxFuel = 36
  EndSelect
  
  If owner = #OWNER_AI And GameDifficulty = #DIFF_BRUTAL
    Units()\hp + 1
  EndIf
  
  Units()\movesLeft = Units()\maxMoves
  Units()\fuel = Units()\maxFuel
EndProcedure



Procedure.b IsSubmarineDetected(subX.i, subY.i, observerOwner.i)
  ForEach Cities()
    If Cities()\owner = observerOwner And Abs(Cities()\x - subX) <= 1 And Abs(Cities()\y - subY) <= 1
      ProcedureReturn #True
    EndIf
  Next
  PushListPosition(Units())
  ForEach Units()
    If Units()\active And Units()\owner = observerOwner And Abs(Units()\x - subX) <= 1 And Abs(Units()\y - subY) <= 1
      PopListPosition(Units())
      ProcedureReturn #True
    EndIf
  Next
  PopListPosition(Units())
  ProcedureReturn #False
EndProcedure



; --- Fog of War & Enemy Ghost Memory ---
Procedure RevealFog(owner.i, cx.i, cy.i, radius.i)
  Protected dx.i, dy.i, nx.i, ny.i, i.i
  For dy = -radius To radius
    For dx = -radius To radius
      nx = cx + dx : ny = cy + dy
      If InBounds(nx, ny)
        i = Idx(nx, ny)
        If owner = #OWNER_PLAYER
          FogPlayer(i) = #FOG_VISIBLE
        ElseIf owner = #OWNER_AI
          FogAI(i) = #FOG_VISIBLE
        EndIf
      EndIf
    Next
  Next
EndProcedure


Procedure UnRevealFog(owner.i, cx.i, cy.i, radius.i)
  Protected dx.i, dy.i, nx.i, ny.i, i.i
  For dy = -radius To radius
    For dx = -radius To radius
      nx = cx + dx : ny = cy + dy
      If InBounds(nx, ny)
        i = Idx(nx, ny)
        If owner = #OWNER_PLAYER
          FogPlayer(i) = #FOG_UNEXPLORED
        ElseIf owner = #OWNER_AI
          FogAI(i) = #FOG_UNEXPLORED
        EndIf
      EndIf
    Next
  Next
EndProcedure



Procedure UpdateGhostMemory()
  Protected idx.i
  ForEach GhostUnits()
    idx = Idx(GhostUnits()\x, GhostUnits()\y)
    If FogPlayer(idx) = #FOG_VISIBLE
      DeleteElement(GhostUnits())
    EndIf
  Next
  
  ForEach Units()
    If Units()\active And Units()\owner = #OWNER_AI And Units()\transportID = 0
      idx = Idx(Units()\x, Units()\y)
      If FogPlayer(idx) = #FOG_VISIBLE
        If Units()\type <> #UNIT_SUBMARINE Or IsSubmarineDetected(Units()\x, Units()\y, #OWNER_PLAYER)
          AddElement(GhostUnits())
          GhostUnits()\type = Units()\type
          GhostUnits()\x = Units()\x
          GhostUnits()\y = Units()\y
          GhostUnits()\turnSeen = TurnNumber
        EndIf
      EndIf
    EndIf
  Next
EndProcedure


Procedure RefreshVisibility(owner.i)
  Protected i.i, cIdx.i
  For i = 0 To MapSize - 1
    If owner = #OWNER_PLAYER And FogPlayer(i) = #FOG_VISIBLE
      FogPlayer(i) = #FOG_SEEN
    ElseIf owner = #OWNER_AI And FogAI(i) = #FOG_VISIBLE
      FogAI(i) = #FOG_SEEN
    EndIf
  Next
  
  ForEach Cities()
    If Cities()\owner = owner
      RevealFog(owner, Cities()\x, Cities()\y, 2)
    EndIf
  Next
  
  ForEach Units()
    If Units()\active And Units()\owner = owner
      RevealFog(owner, Units()\x, Units()\y, 1)
    EndIf
  Next
  
  If owner = #OWNER_PLAYER
    ForEach Cities()
      cIdx = ListIndex(Cities())
      If cIdx >= 0 And cIdx <= 255 And Not CityDiscovered(cIdx)
        If FogPlayer(Idx(Cities()\x, Cities()\y)) = #FOG_VISIBLE
          CityDiscovered(cIdx) = #True
          WriteGameLog("DISCOVERY", "Player discovered " + GetOwnerName(Cities()\owner) + " city #" + Str(cIdx) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ").")
        EndIf
      EndIf
    Next
    UpdateGhostMemory()
  EndIf
EndProcedure


; --- Archipelago Map Generation ---
Procedure ComputeTerrainShading()
  Protected x.i, y.i, idx.i, mask.b, hasLandNeighbor.b, dx.i, dy.i, nx.i, ny.i
  For y = 0 To MapH - 1
    For x = 0 To MapW - 1
      idx = Idx(x, y)
      mask = 0
      If MapTerrain(idx) = #TERRAIN_LAND
        If InBounds(x, y - 1) And MapTerrain(Idx(x, y - 1)) = #TERRAIN_WATER : mask | 1 : EndIf
        If InBounds(x, y + 1) And MapTerrain(Idx(x, y + 1)) = #TERRAIN_WATER : mask | 2 : EndIf
        If InBounds(x - 1, y) And MapTerrain(Idx(x - 1, y)) = #TERRAIN_WATER : mask | 4 : EndIf
        If InBounds(x + 1, y) And MapTerrain(Idx(x + 1, y)) = #TERRAIN_WATER : mask | 8 : EndIf
        If mask = 0 And ((x * 73 + y * 37) % 4 = 0)
          mask | 16
        EndIf
      Else
        hasLandNeighbor = #False
        For dy = -1 To 1
          For dx = -1 To 1
            If dx <> 0 Or dy <> 0
              nx = x + dx : ny = y + dy
              If InBounds(nx, ny) And MapTerrain(Idx(nx, ny)) = #TERRAIN_LAND
                hasLandNeighbor = #True
                Break 2
              EndIf
            EndIf
          Next
        Next
        If hasLandNeighbor : mask | 16 : EndIf
      EndIf
      MapShade(idx) = mask
    Next
  Next
EndProcedure

Procedure GenerateMap(islandCount.i = 45, cityCount.i = 55)
  Protected i.i, x.i, y.i, stepCount.i, dir.i, placed.i, bonusCities.i
  MapSize = MapW * MapH
  FillMemory(@MapTerrain(0), MapSize, #TERRAIN_WATER, #PB_Byte)
  FillMemory(@FogPlayer(0), MapSize, #FOG_UNEXPLORED, #PB_Byte)
  FillMemory(@FogAI(0), MapSize, #FOG_UNEXPLORED, #PB_Byte)
  For i = 0 To MapSize - 1 : MapCityID(i) = -1 : Next
  
  For i = 1 To islandCount
    x = Random(MapW - 8, 7)
    y = Random(MapH - 8, 7)
    For stepCount = 1 To Random(90, 35)
      If InBounds(x, y) : MapTerrain(Idx(x, y)) = #TERRAIN_LAND : EndIf
      dir = Random(3)
      Select dir
        Case 0 : x + 1
        Case 1 : x - 1
        Case 2 : y + 1
        Case 3 : y - 1
      EndSelect
      x = Clamp(x, 2, MapW - 3)
      y = Clamp(y, 2, MapH - 3)
    Next
  Next
  
  ComputeTerrainShading()
  
  ClearList(Cities())
  ClearList(Units())
  ClearList(GhostUnits())
  NextUnitID = 1
  TurnNumber = 1
  
  While placed < cityCount
    x = Random(MapW - 3, 2)
    y = Random(MapH - 3, 2)
    If MapTerrain(Idx(x, y)) = #TERRAIN_LAND And MapCityID(Idx(x, y)) = -1
      AddElement(Cities())
      Cities()\x = x
      Cities()\y = y
      Cities()\owner = #OWNER_NEUTRAL
      Cities()\prodType = #UNIT_ARMY
      Cities()\prodProgress = 0
      MapCityID(Idx(x, y)) = ListIndex(Cities())
      placed + 1
    EndIf
  Wend
  
  If ListSize(Cities()) >= 2
    SelectElement(Cities(), 0)
    Cities()\owner = #OWNER_PLAYER
    SpawnUnit(#OWNER_PLAYER, #UNIT_ARMY, Cities()\x, Cities()\y)
    CenterCameraOn(Cities()\x, Cities()\y)
    
    ; AI starting city + difficulty bonus cities
    bonusCities = 0
    If GameDifficulty = #DIFF_HARD : bonusCities = 1 : EndIf
    If GameDifficulty = #DIFF_BRUTAL : bonusCities = 2 : EndIf
    
    For i = 0 To bonusCities
      If ListSize(Cities()) - 1 - i > 0
        SelectElement(Cities(), ListSize(Cities()) - 1 - i)
        Cities()\owner = #OWNER_AI
        SpawnUnit(#OWNER_AI, #UNIT_ARMY, Cities()\x, Cities()\y)
      EndIf
    Next
  EndIf
  
  RefreshVisibility(#OWNER_PLAYER)
  RefreshVisibility(#OWNER_AI)
EndProcedure



; --- Auto-Skip Unit Selection ---
Procedure.b SelectNextReadyUnit(skipCurrent.b = #False)
  Protected foundCurrent.b = #False
  
  ForEach Units()
    If Units()\id = SelectedUnitID
      foundCurrent = #True
      If Not skipCurrent And Units()\active And Units()\owner = #OWNER_PLAYER And Units()\movesLeft > 0 And Not Units()\sentry And Units()\gotoX = -1
        ProcedureReturn #True
      EndIf
      Continue
    EndIf
    
    If foundCurrent And Units()\active And Units()\owner = #OWNER_PLAYER And Units()\movesLeft > 0 And Not Units()\sentry And Units()\gotoX = -1
      SelectedUnitID = Units()\id
      CenterCameraOn(Units()\x, Units()\y)
      ProcedureReturn #True
    EndIf
  Next
  
  ForEach Units()
    If Units()\id = SelectedUnitID : Break : EndIf
    If Units()\active And Units()\owner = #OWNER_PLAYER And Units()\movesLeft > 0 And Not Units()\sentry And Units()\gotoX = -1
      SelectedUnitID = Units()\id
      CenterCameraOn(Units()\x, Units()\y)
      ProcedureReturn #True
    EndIf
  Next
  
  ForEach Units()
    If Units()\id = SelectedUnitID And Units()\active And Units()\owner = #OWNER_PLAYER And Units()\movesLeft > 0 And Not Units()\sentry And Units()\gotoX = -1
      ProcedureReturn #True
    EndIf
  Next
  
  SelectedUnitID = -1
  ProcedureReturn #False
EndProcedure


Procedure.b SelectNextPlayerCity(reverse.b = #False)
  Protected total.i = ListSize(Cities())
  If total = 0 : ProcedureReturn #False : EndIf
  
  Protected startIdx.i = SelectedCityIdx
  If startIdx < 0 Or startIdx >= total
    If reverse : startIdx = 0 : Else : startIdx = total - 1 : EndIf
  EndIf
  
  Protected stepIdx.i, checkIdx.i
  For stepIdx = 1 To total
    If reverse
      checkIdx = (startIdx - stepIdx + total) % total
    Else
      checkIdx = (startIdx + stepIdx) % total
    EndIf
    
    SelectElement(Cities(), checkIdx)
    If Cities()\owner = #OWNER_PLAYER
      SelectedCityIdx = checkIdx
      HoverX = Cities()\x
      HoverY = Cities()\y
      CenterCameraOn(Cities()\x, Cities()\y)
      LastBattleMsg = "City #" + Str(checkIdx) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + "): Building " + GetUnitName(Cities()\prodType) + " (" + Str(Cities()\prodProgress) + "/" + Str(GetBuildCost(Cities()\prodType, #OWNER_PLAYER)) + ")."
      ProcedureReturn #True
    EndIf
  Next
  
  ProcedureReturn #False
EndProcedure



; --- Movement, Combat, Transport Cargo, Carrier Ops & Air Fuel ---
Procedure.b TryMoveUnit(*u.Unit, dx.i, dy.i)
  Protected nx.i = *u\x + dx
  Protected ny.i = *u\y + dy
  Protected ox.i = *u\x, oy.i = *u\y
  Protected tile.i, cID.i, boarded.b = #False
  Protected deadTransID.i, oldTID.i, oldOwner.i, audible.b, captureChance.i
  Protected actorLabel.s = GetOwnerName(*u\owner) + " " + GetUnitName(*u\type) + " #" + Str(*u\id)
  
  If *u\movesLeft <= 0 Or Not InBounds(nx, ny)
    ProcedureReturn #False
  EndIf
  
  tile = MapTerrain(Idx(nx, ny))
  cID = MapCityID(Idx(nx, ny))
  audible = Bool(*u\owner = #OWNER_PLAYER Or FogPlayer(Idx(nx, ny)) = #FOG_VISIBLE)
  
  ; 1. Combat check against enemy units at destination (skip embarked cargo)
  PushListPosition(Units())
  ForEach Units()
    If Units()\active And Units()\transportID = 0 And Units()\x = nx And Units()\y = ny And Units()\owner <> *u\owner
      Protected targetLabel.s = GetOwnerName(Units()\owner) + " " + GetUnitName(Units()\type) + " #" + Str(Units()\id)
      If Random(1) = 1
        Units()\hp - MaxVal(1, *u\attack)
        If Units()\hp <= 0
          Units()\active = #False
          LastBattleMsg = GetUnitName(*u\type) + " destroyed enemy " + GetUnitName(Units()\type) + " at (" + Str(nx) + "," + Str(ny) + ")!"
          WriteGameLog("BATTLE", actorLabel + " at (" + Str(ox) + "," + Str(oy) + ") ATTACKED & DESTROYED " + targetLabel + " at (" + Str(nx) + "," + Str(ny) + ").")
          If audible : PlaySFX(#SFX_EXPLODE) : EndIf
          If Units()\type = #UNIT_TRANSPORT Or Units()\type = #UNIT_CARRIER
            deadTransID = Units()\id
            PushListPosition(Units())
            ForEach Units()
              If Units()\transportID = deadTransID
                Units()\active = #False
                WriteGameLog("BATTLE", "Embarked " + GetOwnerName(Units()\owner) + " " + GetUnitName(Units()\type) + " #" + Str(Units()\id) + " lost aboard sunken vessel #" + Str(deadTransID) + ".")
              EndIf
            Next
            PopListPosition(Units())
          EndIf
        Else
          LastBattleMsg = GetUnitName(*u\type) + " hit enemy " + GetUnitName(Units()\type) + " (" + Str(Units()\hp) + " HP left)."
          WriteGameLog("BATTLE", actorLabel + " at (" + Str(ox) + "," + Str(oy) + ") HIT " + targetLabel + " at (" + Str(nx) + "," + Str(ny) + ") [" + Str(Units()\hp) + " HP remaining].")
          If audible : PlaySFX(#SFX_HIT) : EndIf
        EndIf
      Else
        *u\hp - MaxVal(1, Units()\attack)
        If *u\hp <= 0
          *u\active = #False
          LastBattleMsg = GetUnitName(*u\type) + " was destroyed attacking " + GetUnitName(Units()\type) + "!"
          WriteGameLog("BATTLE", actorLabel + " at (" + Str(ox) + "," + Str(oy) + ") ATTACKED " + targetLabel + " at (" + Str(nx) + "," + Str(ny) + ") and WAS DESTROYED.")
          If audible : PlaySFX(#SFX_EXPLODE) : EndIf
        Else
          LastBattleMsg = GetUnitName(*u\type) + " took damage attacking " + GetUnitName(Units()\type) + "."
          WriteGameLog("BATTLE", actorLabel + " at (" + Str(ox) + "," + Str(oy) + ") took counter-damage from " + targetLabel + " [" + Str(*u\hp) + " HP remaining].")
          If audible : PlaySFX(#SFX_HIT) : EndIf
        EndIf
      EndIf
      *u\movesLeft - 1
      PopListPosition(Units())
      RefreshVisibility(*u\owner)
      ProcedureReturn #True
    EndIf
  Next
  PopListPosition(Units())
  
  ; 2. City Capture (Armies capture enemy/neutral cities)
  If cID >= 0
    SelectElement(Cities(), cID)
    If Cities()\owner <> *u\owner
      If *u\type = #UNIT_ARMY
        oldOwner = Cities()\owner
        If oldOwner = #OWNER_NEUTRAL
          If *u\owner = #OWNER_PLAYER And TurnNumber <= 8
            captureChance = 90
          Else
            captureChance = 80
          EndIf
        Else
          captureChance = 60
        EndIf
        
        If Random(99) < captureChance
          Cities()\owner = *u\owner
          Cities()\prodProgress = 0
          If *u\owner = #OWNER_PLAYER : CityDiscovered(cID) = #True : EndIf
          If *u\transportID > 0
            PushListPosition(Units())
            ForEach Units()
              If Units()\id = *u\transportID : Units()\cargo - 1 : Break : EndIf
            Next
            PopListPosition(Units())
            *u\transportID = 0
          EndIf
          *u\x = nx : *u\y = ny
          LastBattleMsg = "City at (" + Str(nx) + "," + Str(ny) + ") captured!"
          WriteGameLog("CITY", actorLabel + " CAPTURED " + GetOwnerName(oldOwner) + " city #" + Str(cID) + " at (" + Str(nx) + "," + Str(ny) + ") from (" + Str(ox) + "," + Str(oy) + ").")
          If *u\owner = #OWNER_PLAYER
            PlaySFX(#SFX_CAPTURE)
          ElseIf audible
            PlaySFX(#SFX_EXPLODE)
          EndIf
        Else
          *u\active = #False
          LastBattleMsg = "Army defeated assaulting city at (" + Str(nx) + "," + Str(ny) + ")!"
          WriteGameLog("CITY", actorLabel + " FAILED assault on " + GetOwnerName(oldOwner) + " city #" + Str(cID) + " at (" + Str(nx) + "," + Str(ny) + ") and was destroyed.")
          If audible : PlaySFX(#SFX_EXPLODE) : EndIf
        EndIf
        *u\movesLeft = 0
        RefreshVisibility(*u\owner)
        ProcedureReturn #True
      EndIf
      ProcedureReturn #False
    EndIf
  EndIf
  
  ; 3. Army Boarding & Disembarking Rules (Transports hold up to 6 Armies)
  If *u\type = #UNIT_ARMY
    If tile = #TERRAIN_WATER And cID = -1
      PushListPosition(Units())
      ForEach Units()
        If Units()\active And Units()\owner = *u\owner And Units()\type = #UNIT_TRANSPORT And Units()\x = nx And Units()\y = ny
          If Units()\cargo < 6
            If *u\transportID > 0
              oldTID = *u\transportID
              PushListPosition(Units())
              ForEach Units()
                If Units()\id = oldTID : Units()\cargo - 1 : Break : EndIf
              Next
              PopListPosition(Units())
            EndIf
            Units()\cargo + 1
            *u\transportID = Units()\id
            *u\x = nx : *u\y = ny
            *u\movesLeft = 0
            boarded = #True
            WriteGameLog("MOVE", actorLabel + " BOARDED Transport #" + Str(Units()\id) + " at (" + Str(nx) + "," + Str(ny) + ") [Cargo: " + Str(Units()\cargo) + "/6].")
            If *u\owner = #OWNER_PLAYER : PlaySFX(#SFX_MOVE) : EndIf
            Break
          EndIf
        EndIf
      Next
      PopListPosition(Units())
      If boarded
        RefreshVisibility(*u\owner)
        ProcedureReturn #True
      EndIf
      ProcedureReturn #False
    ElseIf tile = #TERRAIN_LAND And *u\transportID > 0
      oldTID = *u\transportID
      PushListPosition(Units())
      ForEach Units()
        If Units()\id = oldTID : Units()\cargo - 1 : Break : EndIf
      Next
      PopListPosition(Units())
      *u\transportID = 0
      WriteGameLog("MOVE", actorLabel + " DISEMBARKED from Transport #" + Str(oldTID) + " onto land at (" + Str(nx) + "," + Str(ny) + ").")
    EndIf
  EndIf
  
  ; 4. Fighter Carrier Landing & Launching (Carriers hold up to 8 Fighters)
  If *u\type = #UNIT_FIGHTER
    If *u\transportID > 0
      oldTID = *u\transportID
      PushListPosition(Units())
      ForEach Units()
        If Units()\id = oldTID : Units()\cargo - 1 : Break : EndIf
      Next
      PopListPosition(Units())
      *u\transportID = 0
      WriteGameLog("MOVE", actorLabel + " LAUNCHED from Carrier #" + Str(oldTID) + " toward (" + Str(nx) + "," + Str(ny) + ").")
    EndIf
    
    PushListPosition(Units())
    ForEach Units()
      If Units()\active And Units()\owner = *u\owner And Units()\type = #UNIT_CARRIER And Units()\x = nx And Units()\y = ny And Units()\cargo < 8
        Units()\cargo + 1
        *u\transportID = Units()\id
        *u\x = nx : *u\y = ny
        *u\fuel = *u\maxFuel
        *u\movesLeft = 0
        boarded = #True
        WriteGameLog("MOVE", actorLabel + " LANDED & refueled on Carrier #" + Str(Units()\id) + " at (" + Str(nx) + "," + Str(ny) + ") [Cargo: " + Str(Units()\cargo) + "/8].")
        If *u\owner = #OWNER_PLAYER : PlaySFX(#SFX_MOVE) : EndIf
        Break
      EndIf
    Next
    PopListPosition(Units())
    If boarded
      RefreshVisibility(*u\owner)
      ProcedureReturn #True
    EndIf
  EndIf
  
  ; 5. Naval Terrain Restrictions (Air units ignore terrain)
  If IsNavalUnit(*u\type) And tile = #TERRAIN_LAND And cID = -1
    ProcedureReturn #False
  EndIf
  
  ; 6. Execute Move
  *u\x = nx
  *u\y = ny
  *u\movesLeft - 1
  WriteGameLog("MOVE", actorLabel + " moved (" + Str(ox) + "," + Str(oy) + ") -> (" + Str(nx) + "," + Str(ny) + ") [Moves left: " + Str(*u\movesLeft) + "].")
  If *u\owner = #OWNER_PLAYER And *u\gotoX = -1
    PlaySFX(#SFX_MOVE)
  EndIf
  
  ; Sync embarked cargo coordinates if a Transport or Carrier moved
  If (*u\type = #UNIT_TRANSPORT Or *u\type = #UNIT_CARRIER) And *u\cargo > 0
    PushListPosition(Units())
    ForEach Units()
      If Units()\active And Units()\transportID = *u\id
        Units()\x = nx : Units()\y = ny
      EndIf
    Next
    PopListPosition(Units())
  EndIf
  
  ; Air unit fuel burn & city refueling or NavalSeaDrone fuel check
  If IsAirUnit(*u\type) Or *u\type = #UNIT_NAVALSEADRONE
    *u\fuel - 1
    If cID >= 0
      SelectElement(Cities(), cID)
      If Cities()\owner = *u\owner
        *u\fuel = *u\maxFuel
        *u\movesLeft = 0
        WriteGameLog("AIR", actorLabel + " landed(or docked) and refueled at friendly city #" + Str(cID) + " (" + Str(nx) + "," + Str(ny) + ").")
      EndIf
    EndIf
    If *u\fuel <= 0
      *u\active = #False
      If *u\type = #UNIT_NAVALSEADRONE
        LastBattleMsg = GetUnitName(*u\type) + " ran out of fuel and self-destructed!"
      Else
        LastBattleMsg = GetUnitName(*u\type) + " ran out of fuel and crashed!"
      EndIf
      WriteGameLog("AIR", actorLabel + " RAN OUT OF FUEL and crashed at (" + Str(nx) + "," + Str(ny) + ")!")
      If *u\owner = #OWNER_PLAYER : PlaySFX(#SFX_EXPLODE) : EndIf
    EndIf
  EndIf
  
  RefreshVisibility(*u\owner)
  ProcedureReturn #True
EndProcedure



; --- City Production & Dijkstra Pathfinding Helpers ---
Procedure.i GetBuildCost(type.i, owner.i = #OWNER_PLAYER)
  Protected baseCost.i = 6
  Select type
    Case #UNIT_ARMY       : baseCost = 4
    Case #UNIT_FIGHTER    : baseCost = 6
    Case #UNIT_TRANSPORT  : baseCost = 8
    Case #UNIT_SUBMARINE  : baseCost = 8
    Case #UNIT_DESTROYER  : baseCost = 10
    Case #UNIT_BOMBER     : baseCost = 12
    Case #UNIT_CARRIER    : baseCost = 14
    Case #UNIT_BATTLESHIP : baseCost = 16
    Case #UNIT_NAVALSEADRONE : baseCost = 8
  EndSelect
  
  If owner = #OWNER_AI
    Select GameDifficulty
      Case #DIFF_EASY   : baseCost = Int(baseCost * 1.25)
      Case #DIFF_HARD   : baseCost = MaxVal(2, Int(baseCost * 0.80))
      Case #DIFF_BRUTAL : baseCost = MaxVal(2, Int(baseCost * 0.65))
    EndSelect
  EndIf
  ProcedureReturn baseCost
EndProcedure


Procedure.b IsCoastalTile(x.i, y.i)
  Protected dx.i, dy.i, nx.i, ny.i
  For dy = -1 To 1
    For dx = -1 To 1
      If dx <> 0 Or dy <> 0
        nx = x + dx : ny = y + dy
        If InBounds(nx, ny) And MapTerrain(Idx(nx, ny)) = #TERRAIN_WATER
          ProcedureReturn #True
        EndIf
      EndIf
    Next
  Next
  ProcedureReturn #False
EndProcedure


Procedure ProcessProduction(owner.i)
  Protected aiArmies.i = 0, aiTransports.i = 0, r.i
  If owner = #OWNER_AI
    ForEach Units()
      If Units()\active And Units()\owner = #OWNER_AI
        If Units()\type = #UNIT_ARMY : aiArmies + 1 : EndIf
        If Units()\type = #UNIT_TRANSPORT : aiTransports + 1 : EndIf
      EndIf
    Next
  EndIf

  ForEach Cities()
    If Cities()\owner = owner
      Cities()\prodProgress + 1
      If Cities()\prodProgress >= GetBuildCost(Cities()\prodType, owner)
        SpawnUnit(owner, Cities()\prodType, Cities()\x, Cities()\y)
        WriteGameLog("BUILD", GetOwnerName(owner) + " city #" + Str(ListIndex(Cities())) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ") produced " + GetUnitName(Cities()\prodType) + " #" + Str(NextUnitID - 1) + ".")
        Cities()\prodProgress = 0
        If owner = #OWNER_PLAYER
          LastBattleMsg = "City at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ") completed " + GetUnitName(Cities()\prodType) + "!"
          PlaySFX(#SFX_BUILD)
        ElseIf owner = #OWNER_AI
          If IsCoastalTile(Cities()\x, Cities()\y)
            If aiArmies >= 2 And aiTransports = 0
              Cities()\prodType = #UNIT_TRANSPORT
              aiTransports + 1
            Else
              r = Random(9)
              Select r
                Case 0, 1 : Cities()\prodType = #UNIT_DESTROYER
                Case 2    : Cities()\prodType = #UNIT_SUBMARINE
                Case 3    : Cities()\prodType = #UNIT_BATTLESHIP
                Case 4    : Cities()\prodType = #UNIT_CARRIER
                Case 5    : Cities()\prodType = #UNIT_TRANSPORT
                Case 6    : Cities()\prodType = #UNIT_NAVALSEADRONE
                Default   : Cities()\prodType = #UNIT_ARMY : aiArmies + 1
              EndSelect
            EndIf
          Else
            r = Random(5)
            Select r
              Case 0  : Cities()\prodType = #UNIT_FIGHTER
              Case 1  : Cities()\prodType = #UNIT_BOMBER
              Default : Cities()\prodType = #UNIT_ARMY : aiArmies + 1
            EndSelect
          EndIf
        EndIf
      EndIf
    EndIf
  Next
EndProcedure



Procedure BuildDijkstraMap(mode.i)
  Protected head.i = 0, tail.i = 0, curr.i, cx.i, cy.i, dx.i, dy.i, nx.i, ny.i, nIdx.i, tile.i
  For curr = 0 To MapSize - 1
    If DistGrid(curr) = 0
      BFSQueue(tail) = curr
      tail + 1
    EndIf
  Next
  
  While head < tail
    curr = BFSQueue(head) : head + 1
    cx = curr % MapW
    cy = curr / MapW
    For dy = -1 To 1
      For dx = -1 To 1
        If dx <> 0 Or dy <> 0
          nx = cx + dx : ny = cy + dy
          If InBounds(nx, ny)
            nIdx = Idx(nx, ny)
            If DistGrid(nIdx) = 999999
              tile = MapTerrain(nIdx)
              If mode = 2 Or (mode = 0 And (tile = #TERRAIN_LAND Or MapCityID(nIdx) >= 0)) Or (mode = 1 And (tile = #TERRAIN_WATER Or MapCityID(nIdx) >= 0))
                DistGrid(nIdx) = DistGrid(curr) + 1
                BFSQueue(tail) = nIdx
                tail + 1
              EndIf
            EndIf
          EndIf
        EndIf
      Next
    Next
  Wend
EndProcedure








Procedure.b StepAlongDijkstra(*u.Unit)
  Protected bestScore.i = DistGrid(Idx(*u\x, *u\y))
  Protected bestDX.i = 0, bestDY.i = 0, dx.i, dy.i, nx.i, ny.i, score.i
  
  For dy = -1 To 1
    For dx = -1 To 1
      If dx <> 0 Or dy <> 0
        nx = *u\x + dx : ny = *u\y + dy
        If InBounds(nx, ny)
          score = DistGrid(Idx(nx, ny))
          If score < bestScore
            bestScore = score
            bestDX = dx : bestDY = dy
          EndIf
        EndIf
      EndIf
    Next
  Next
  
  If bestDX <> 0 Or bestDY <> 0
    ProcedureReturn TryMoveUnit(*u, bestDX, bestDY)
  EndIf
  ProcedureReturn #False
EndProcedure


; --- Amphibious AI & Turn Management ---


Procedure RunAITurn()
  Protected i.i, dx.i, dy.i, nx.i, ny.i, moved.b
  
  ForEach Units()
    If Units()\active And Units()\owner = #OWNER_AI
      Units()\movesLeft = Units()\maxMoves
      
      While Units()\movesLeft > 0 And Units()\active
        For i = 0 To MapSize - 1 : DistGrid(i) = 999999 : Next
        moved = #False
        
        Select Units()\type
          Case #UNIT_ARMY
            If Units()\transportID > 0
              For dy = -1 To 1
                For dx = -1 To 1
                  nx = Units()\x + dx : ny = Units()\y + dy
                  If InBounds(nx, ny) And (MapTerrain(Idx(nx, ny)) = #TERRAIN_LAND Or MapCityID(Idx(nx, ny)) >= 0)
                    If TryMoveUnit(@Units(), dx, dy) : moved = #True : Break 2 : EndIf
                  EndIf
                Next
              Next
              If Not moved : Units()\movesLeft = 0 : EndIf
            Else
              ForEach Cities()
                If Cities()\owner <> #OWNER_AI : DistGrid(Idx(Cities()\x, Cities()\y)) = 0 : EndIf
              Next
              BuildDijkstraMap(0)
              If DistGrid(Idx(Units()\x, Units()\y)) < 999999
                moved = StepAlongDijkstra(@Units())
              Else
                For i = 0 To MapSize - 1 : DistGrid(i) = 999999 : Next
                PushListPosition(Units())
                ForEach Units()
                  If Units()\active And Units()\owner = #OWNER_AI And Units()\type = #UNIT_TRANSPORT And Units()\cargo < 6
                    For dy = -1 To 1
                      For dx = -1 To 1
                        nx = Units()\x + dx : ny = Units()\y + dy
                        If InBounds(nx, ny) And MapTerrain(Idx(nx, ny)) = #TERRAIN_LAND
                          DistGrid(Idx(nx, ny)) = 0
                        EndIf
                      Next
                    Next
                  EndIf
                Next
                PopListPosition(Units())
                BuildDijkstraMap(0)
                moved = StepAlongDijkstra(@Units())
                If Not moved
                  For dy = -1 To 1
                    For dx = -1 To 1
                      If TryMoveUnit(@Units(), dx, dy) : moved = #True : Break 2 : EndIf
                    Next
                  Next
                EndIf
              EndIf
            EndIf
            
          Case #UNIT_TRANSPORT
            If Units()\cargo = 0
              PushListPosition(Units())
              ForEach Units()
                If Units()\active And Units()\owner = #OWNER_AI And Units()\type = #UNIT_ARMY And Units()\transportID = 0
                  For dy = -1 To 1
                    For dx = -1 To 1
                      nx = Units()\x + dx : ny = Units()\y + dy
                      If InBounds(nx, ny) And MapTerrain(Idx(nx, ny)) = #TERRAIN_WATER
                        DistGrid(Idx(nx, ny)) = 0
                      EndIf
                    Next
                  Next
                EndIf
              Next
              PopListPosition(Units())
              BuildDijkstraMap(1)
              moved = StepAlongDijkstra(@Units())
            Else
              ForEach Cities()
                If Cities()\owner <> #OWNER_AI
                  For dy = -1 To 1
                    For dx = -1 To 1
                      nx = Cities()\x + dx : ny = Cities()\y + dy
                      If InBounds(nx, ny) And MapTerrain(Idx(nx, ny)) = #TERRAIN_WATER
                        DistGrid(Idx(nx, ny)) = 0
                      EndIf
                    Next
                  Next
                EndIf
              Next
              BuildDijkstraMap(1)
              moved = StepAlongDijkstra(@Units())
            EndIf
            
          Case #UNIT_DESTROYER, #UNIT_SUBMARINE, #UNIT_CARRIER, #UNIT_BATTLESHIP, #UNIT_FIGHTER, #UNIT_BOMBER,#UNIT_NAVALSEADRONE
            PushListPosition(Units())
            ForEach Units()
              If Units()\active And Units()\owner = #OWNER_PLAYER And FogAI(Idx(Units()\x, Units()\y)) = #FOG_VISIBLE
                If Units()\type <> #UNIT_SUBMARINE Or IsSubmarineDetected(Units()\x, Units()\y, #OWNER_AI)
                  DistGrid(Idx(Units()\x, Units()\y)) = 0
                EndIf
              EndIf
            Next
            PopListPosition(Units())
            ForEach Cities()
              If Cities()\owner <> #OWNER_AI : DistGrid(Idx(Cities()\x, Cities()\y)) = 0 : EndIf
            Next
            If IsAirUnit(Units()\type) : BuildDijkstraMap(2) : Else : BuildDijkstraMap(1) : EndIf
            moved = StepAlongDijkstra(@Units())
        EndSelect
        
        If Not moved : Units()\movesLeft = 0 : EndIf
      Wend
    EndIf
  Next
  
  ProcessProduction(#OWNER_AI)
EndProcedure

Procedure ExecuteUnitGoTo(*u.Unit)
  Protected i.i, mode.i, moved.b, enemyNear.b
  If Not *u\active Or *u\gotoX < 0 Or *u\gotoY < 0 : ProcedureReturn : EndIf
  
  If IsAirUnit(*u\type)
    mode = 2
  ElseIf IsNavalUnit(*u\type)
    mode = 1
  Else
    mode = 0
  EndIf
  
  While *u\movesLeft > 0 And *u\active And *u\gotoX >= 0
    If *u\x = *u\gotoX And *u\y = *u\gotoY
      *u\gotoX = -1 : *u\gotoY = -1
      LastBattleMsg = GetUnitName(*u\type) + " arrived at destination (" + Str(*u\x) + "," + Str(*u\y) + ")."
      Break
    EndIf
    
    enemyNear = #False
    PushListPosition(Units())
    ForEach Units()
      If Units()\active And Units()\owner = #OWNER_AI And Units()\transportID = 0
        If Abs(Units()\x - *u\x) <= 1 And Abs(Units()\y - *u\y) <= 1
          If Units()\type <> #UNIT_SUBMARINE Or IsSubmarineDetected(Units()\x, Units()\y, #OWNER_PLAYER)
            enemyNear = #True
            Break
          EndIf
        EndIf
      EndIf
    Next
    PopListPosition(Units())
    
    If enemyNear
      *u\gotoX = -1 : *u\gotoY = -1
      LastBattleMsg = GetUnitName(*u\type) + " halted Go-To order: enemy spotted nearby!"
      Break
    EndIf
    
    For i = 0 To MapSize - 1 : DistGrid(i) = 999999 : Next
    DistGrid(Idx(*u\gotoX, *u\gotoY)) = 0
    BuildDijkstraMap(mode)
    
    moved = StepAlongDijkstra(*u)
    If Not moved
      *u\gotoX = -1 : *u\gotoY = -1
      LastBattleMsg = GetUnitName(*u\type) + " canceled Go-To order (path blocked)."
      Break
    EndIf
  Wend
EndProcedure

Procedure CheckVictoryCondition()
  If GameOver : ProcedureReturn : EndIf
  
  Protected playerCities.i = 0, aiCities.i = 0, neutralCities.i = 0
  Protected playerArmies.i = 0, aiArmies.i = 0
  Protected playerUnits.i = 0, aiUnits.i = 0
  Protected i.i, summary.s, title.s
  
  ForEach Cities()
    Select Cities()\owner
      Case #OWNER_PLAYER  : playerCities + 1
      Case #OWNER_AI      : aiCities + 1
      Case #OWNER_NEUTRAL : neutralCities + 1
    EndSelect
  Next
  
  ForEach Units()
    If Units()\active
      If Units()\owner = #OWNER_PLAYER
        playerUnits + 1
        If Units()\type = #UNIT_ARMY : playerArmies + 1 : EndIf
      ElseIf Units()\owner = #OWNER_AI
        aiUnits + 1
        If Units()\type = #UNIT_ARMY : aiArmies + 1 : EndIf
      EndIf
    EndIf
  Next
  
  If aiCities = 0 And aiArmies = 0
    GameOver = #True
    title = "Victory!"
    summary = "Total Conquest achieved on Turn " + Str(TurnNumber) + "!" + #LF$ + #LF$
    PlaySFX(#SFX_VICTORY)
  ElseIf playerCities = 0 And playerArmies = 0
    GameOver = #True
    title = "Defeat!"
    summary = "Your empire has fallen on Turn " + Str(TurnNumber) + "." + #LF$ + #LF$
    PlaySFX(#SFX_DEFEAT)
  EndIf
  
  If GameOver
    For i = 0 To MapSize - 1
      FogPlayer(i) = #FOG_VISIBLE
    Next
    
    summary + "Final Empire Standings:" + #LF$
    summary + "? Your Cities: " + Str(playerCities) + " (Active Units: " + Str(playerUnits) + ")" + #LF$
    summary + "? Enemy Cities: " + Str(aiCities) + " (Active Units: " + Str(aiUnits) + ")" + #LF$
    summary + "? Neutral Cities: " + Str(neutralCities) + #LF$ + #LF$
    summary + "The full map is now revealed. Click 'New Game (F2)' to play again."
    
    WriteGameLog("GAMEOVER", title + " on Turn " + Str(TurnNumber) + " | Player Cities: " + Str(playerCities) + ", AI Cities: " + Str(aiCities) + ", Neutral: " + Str(neutralCities) + ".")
    LastBattleMsg = title + " Game ended on Turn " + Str(TurnNumber) + "."
    DrawGame(0, 2)
    MessageRequester(title, summary, #PB_MessageRequester_Ok)
  EndIf
EndProcedure



Procedure ProcessAllPlayerGoToOrders()
  ForEach Units()
    If Units()\active And Units()\owner = #OWNER_PLAYER And Units()\gotoX >= 0 And Units()\movesLeft > 0
      ExecuteUnitGoTo(@Units())
    EndIf
  Next
EndProcedure




Procedure EndPlayerTurn()
  If GameOver : ProcedureReturn : EndIf
  
  Protected cID.i
  WriteGameLog("TURN", "--- Player ending Turn " + Str(TurnNumber) + " ---")
  ProcessAllPlayerGoToOrders()
  ProcessProduction(#OWNER_PLAYER)
  CheckVictoryCondition()
  If GameOver : ProcedureReturn : EndIf
  
  WriteGameLog("TURN", "--- AI Turn " + Str(TurnNumber) + " started ---")
  RunAITurn()
  CheckVictoryCondition()
  If GameOver : ProcedureReturn : EndIf
  
  ForEach Units()
    If Units()\active And Units()\owner = #OWNER_PLAYER
      Units()\movesLeft = Units()\maxMoves
      If IsAirUnit(Units()\type)
        cID = MapCityID(Idx(Units()\x, Units()\y))
        If cID >= 0
          SelectElement(Cities(), cID)
          If Cities()\owner = #OWNER_PLAYER : Units()\fuel = Units()\maxFuel : EndIf
        ElseIf Units()\type = #UNIT_FIGHTER And Units()\transportID > 0
          Units()\fuel = Units()\maxFuel
        EndIf
      EndIf
    EndIf
  Next
  RefreshVisibility(#OWNER_PLAYER)
  TurnNumber + 1
  WriteGameLog("TURN", "=== Turn " + Str(TurnNumber) + " started ===")
  PlaySFX(#SFX_TURN)
  
  ProcessAllPlayerGoToOrders()
  SelectNextReadyUnit()
  RefreshVisibility(#OWNER_PLAYER) ; added by kp
EndProcedure


Procedure StartNewGame(islands.i = 45, cities.i = 55)
  Protected i.i, f.i
  For i = 0 To 255 : CityDiscovered(i) = #False : Next
  
  f = CreateFile(#PB_Any, LogFilePath)
  If f
    WriteStringN(f, "=== Strategic CloneQuest Log | Map: " + Str(MapW) + "x" + Str(MapH) + " | Difficulty: " + GetDifficultyName(GameDifficulty) + " | " + FormatDate("%yyyy-%mm-%dd %hh:%ii:%ss", Date()) + " ===")
    CloseFile(f)
  EndIf
  
  GameOver = #False
  SelectedUnitID = -1
  HoverX = -1 : HoverY = -1
  LastBattleMsg = "New " + Str(MapW) + "x" + Str(MapH) + " game (" + GetDifficultyName(GameDifficulty) + ")."
  GenerateMap(islands, cities)
  
  ForEach Cities()
    If Cities()\owner = #OWNER_PLAYER
      WriteGameLog("START", "Player starting city #" + Str(ListIndex(Cities())) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ").")
    ElseIf Cities()\owner = #OWNER_AI
      WriteGameLog("START", "AI starting city #" + Str(ListIndex(Cities())) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ").")
    EndIf
  Next
  
  ForEach Units()
    If Units()\owner = #OWNER_PLAYER : SelectedUnitID = Units()\id : Break : EndIf
  Next
  UpdateSidebar()
  DrawGame(0, 2)
  SetActiveGadget(0)
EndProcedure

Procedure SaveGame(filePath.s)
  Protected f.i = CreateFile(#PB_Any, SavefilePath)
  If f
    WriteLong(f, $53435133) ; Magic header "SCQ3" (Dynamic MapSize + Difficulty)
    WriteInteger(f, MapW)
    WriteInteger(f, MapH)
    WriteInteger(f, GameDifficulty)
    WriteInteger(f, TurnNumber)
    WriteInteger(f, NextUnitID)
    WriteInteger(f, SelectedUnitID)
    WriteInteger(f, CamX)
    WriteInteger(f, CamY)
    
    WriteData(f, @MapTerrain(0), MapSize)
    WriteData(f, @MapCityID(0), MapSize * SizeOf(Word))
    WriteData(f, @FogPlayer(0), MapSize)
    WriteData(f, @FogAI(0), MapSize)
    WriteData(f, @CityDiscovered(0), 256)
    
    WriteInteger(f, ListSize(Cities()))
    ForEach Cities() : WriteData(f, @Cities(), SizeOf(City)) : Next
    
    WriteInteger(f, ListSize(Units()))
    ForEach Units() : WriteData(f, @Units(), SizeOf(Unit)) : Next
    
    WriteInteger(f, ListSize(GhostUnits()))
    ForEach GhostUnits() : WriteData(f, @GhostUnits(), SizeOf(GhostUnit)) : Next
    
    CloseFile(f)
    LastBattleMsg = "Saved game to " + GetFilePart(SavefilePath)
    WriteGameLog("SYSTEM", "Saved game (" + Str(MapW) + "x" + Str(MapH) + ", " + GetDifficultyName(GameDifficulty) + ").")
  EndIf
EndProcedure

Procedure.b LoadGame(filePath.s)
  Protected f.i = ReadFile(#PB_Any, filePath)
  Protected count.i, i.i
  If f
    If ReadLong(f) <> $53435133 : CloseFile(f) : ProcedureReturn #False : EndIf
    MapW = ReadInteger(f)
    MapH = ReadInteger(f)
    MapSize = MapW * MapH
    GameDifficulty = ReadInteger(f)
    TurnNumber = ReadInteger(f)
    NextUnitID = ReadInteger(f)
    SelectedUnitID = ReadInteger(f)
    CamX = ReadInteger(f)
    CamY = ReadInteger(f)
    
    ReadData(f, @MapTerrain(0), MapSize)
    ReadData(f, @MapCityID(0), MapSize * SizeOf(Word))
    ReadData(f, @FogPlayer(0), MapSize)
    ReadData(f, @FogAI(0), MapSize)
    ReadData(f, @CityDiscovered(0), 256)
    
    ClearList(Cities())
    count = ReadInteger(f)
    For i = 1 To count : AddElement(Cities()) : ReadData(f, @Cities(), SizeOf(City)) : Next
    
    ClearList(Units())
    count = ReadInteger(f)
    For i = 1 To count : AddElement(Units()) : ReadData(f, @Units(), SizeOf(Unit)) : Next
    
    ClearList(GhostUnits())
    count = ReadInteger(f)
    For i = 1 To count : AddElement(GhostUnits()) : ReadData(f, @GhostUnits(), SizeOf(GhostUnit)) : Next
    
    CloseFile(f)
    ComputeTerrainShading()
    LastBattleMsg = "Loaded " + Str(MapW) + "x" + Str(MapH) + " (" + GetDifficultyName(GameDifficulty) + ")."
    WriteGameLog("SYSTEM", LastBattleMsg)
    ProcedureReturn #True
  EndIf
  ProcedureReturn #False
EndProcedure



Procedure DrawSpritePattern(img.i, Array rows.s(1), mainCol.i, hiCol.i, outCol.i)
  Protected x.i, y.i, ch.s
  If StartDrawing(ImageOutput(img))
    DrawingMode(#PB_2DDrawing_AllChannels)
    Box(0, 0, 18, 18, RGBA(0, 0, 0, 0)) ; Clear transparent background
    
    For y = 0 To 15
      For x = 0 To 15
        ch = Mid(rows(y), x + 1, 1)
        Select ch
          Case "O" : Plot(x + 1, y + 1, outCol)
          Case "#" : Plot(x + 1, y + 1, mainCol)
          Case "+" : Plot(x + 1, y + 1, hiCol)
        EndSelect
      Next
    Next
    StopDrawing()
  EndIf
EndProcedure

Procedure InitUnitSprites()
  Protected uType.i, style.i, mainCol.i, hiCol.i, outCol.i
  Protected Dim p.s(15)
  
  For style = 0 To 2
    Select style
      Case 0 ; Player (Gold / Bright Yellow)
        mainCol = RGBA(245, 210, 45, 255)
        hiCol   = RGBA(255, 255, 190, 255)
        outCol  = RGBA(25, 20, 10, 255)
      Case 1 ; AI (Crimson / Coral)
        mainCol = RGBA(235, 55, 55, 255)
        hiCol   = RGBA(255, 175, 175, 255)
        outCol  = RGBA(30, 10, 10, 255)
      Case 2 ; Ghost Memory (Translucent Violet)
        mainCol = RGBA(165, 85, 195, 205)
        hiCol   = RGBA(230, 190, 250, 215)
        outCol  = RGBA(30, 15, 40, 215)
    EndSelect
    
    For uType = 1 To 9
      UnitSprites(uType, style) = CreateImage(#PB_Any, 18, 18, 32, #PB_Image_Transparent)
      Select uType
        Case #UNIT_ARMY ; Tank / Armored Infantry Silhouette
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = ".....OOOOOO....."
          p(3)  = "....O######OOOO."
          p(4)  = "....O##++######O"
          p(5)  = "....O##########O"
          p(6)  = "..OOOOOOOOOOOO.."
          p(7)  = ".O############O."
          p(8)  = "O##############O"
          p(9)  = "O#O##O##O##O##OO"
          p(10) = ".OOOOOOOOOOOOOO."
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_FIGHTER ; Swept-Wing Jet Fighter
          p(0)  = ".......OO......."
          p(1)  = "......O##O......"
          p(2)  = "......O++O......"
          p(3)  = "......O++O......"
          p(4)  = ".....O####O....."
          p(5)  = "....O######O...."
          p(6)  = "..OO########OO.."
          p(7)  = ".O############O."
          p(8)  = "O##############O"
          p(9)  = "OOOOO######OOOOO"
          p(10) = ".....O####O....."
          p(11) = "....O######O...."
          p(12) = "...O###OO###O..."
          p(13) = "...OOO....OOO..."
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_BOMBER ; Heavy Twin-Engine Delta Bomber
          p(0)  = ".......OO......."
          p(1)  = "......O##O......"
          p(2)  = "......O++O......"
          p(3)  = ".....O####O....."
          p(4)  = "....O######O...."
          p(5)  = "...O########O..."
          p(6)  = "..O##O####O##O.."
          p(7)  = ".O###O####O###O."
          p(8)  = "O####O####O####O"
          p(9)  = "O##############O"
          p(10) = "OOOOO######OOOOO"
          p(11) = ".....O####O....."
          p(12) = "...OO######OO..."
          p(13) = "..O##########O.."
          p(14) = "..OOOOOOOOOOOO.."
          p(15) = "................"
          
        Case #UNIT_TRANSPORT ; Cargo Hull with Raised Bow & Ramp
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = "..........OOO..."
          p(3)  = ".........O###O.."
          p(4)  = ".........O#+#O.."
          p(5)  = "..OO.....O###O.."
          p(6)  = ".O##OOOOOO###OO."
          p(7)  = "O##############O"
          p(8)  = "O##+++####+++##O"
          p(9)  = ".O############O."
          p(10) = "..OOOOOOOOOOOO.."
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_DESTROYER ; Fast Escort Warship with Forward Turret
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = ".......OO......."
          p(3)  = "......O##O......"
          p(4)  = "......O+#O......"
          p(5)  = "...OO.O##O......"
          p(6)  = ".OO##OO##OOOOOO."
          p(7)  = "O##############O"
          p(8)  = ".O############O."
          p(9)  = "..OOOOOOOOOOOO.."
          p(10) = "................"
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_SUBMARINE ; Low-Profile Hull with Conning Tower & Periscope
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = ".......OO......."
          p(3)  = ".......O#O......"
          p(4)  = "......O###O....."
          p(5)  = "......O#+#O....."
          p(6)  = "..OOOOOOOOOOOO.."
          p(7)  = ".O############O."
          p(8) = "O##############O"
          p(9)  = ".OOOOOOOOOOOOOO."
          p(10) = "................"
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_CARRIER ; Flat-Top Flight Deck with Offset Island
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = "..........OOO..."
          p(3)  = ".........O###O.."
          p(4)  = ".........O#+#O.."
          p(5)  = ".OOOOOOOOOOOOOO."
          p(6)  = "O++##++##++##++O"
          p(7)  = "O##############O"
          p(8)  = ".O############O."
          p(9)  = "..OOOOOOOOOOOO.."
          p(10) = "................"
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
          
        Case #UNIT_BATTLESHIP ; Heavy Dreadnought with Dual Turrets & Superstructure
          p(0)  = "................"
          p(1)  = ".......OO......."
          p(2)  = "......O##O......"
          p(3)  = ".....O#++#O....."
          p(4)  = "..OO.O####O.OO.."
          p(5)  = ".O##OO####OO##O."
          p(6)  = "O##############O"
          p(7)  = "O##++######++##O"
          p(8)  = ".O############O."
          p(9)  = "..OOOOOOOOOOOO.."
          p(10) = "................"
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
            Case #UNIT_NAVALSEADRONE ; just a Low-Profile Hull
          p(0)  = "................"
          p(1)  = "................"
          p(2)  = "................"
          p(3)  = "................"
          p(4)  = "................"
          p(5)  = ".......##......."
          p(6)  = "..OOOOOOOOOOOO.."
          p(7)  = ".O############O."
          p(8) = "O######OO######O"
          p(9)  = ".OOOOOOOOOOOOOO."
          p(10) = "................"
          p(11) = "................"
          p(12) = "................"
          p(13) = "................"
          p(14) = "................"
          p(15) = "................"
      EndSelect
      DrawSpritePattern(UnitSprites(uType, style), p(), mainCol, hiCol, outCol)
    Next
  Next
EndProcedure


; --- Viewport & Minimap Rendering --
Procedure DrawGame(mainCanvas.i, miniCanvas.i)
  Protected vx.i, vy.i, mx.i, my.i, idx.i, fog.b, col.i, beachCol.i, shade.b, canSeeUnit.b, spriteStyle.i
  Protected selX.i = -1, selY.i = -1, gx.i = -1, gy.i = -1
  Protected ox.i = #RULER_PX, oy.i = #RULER_PX
  Protected px.i, py.i, lbl.s, txtCol.i
  
  ; Always clamp camera inside current MapW x MapH bounds before drawing
  CamX = Clamp(CamX, 0, MaxVal(0, MapW - #VIEW_W))
  CamY = Clamp(CamY, 0, MaxVal(0, MapH - #VIEW_H))
  
  ; Find selected unit coordinates early so we can highlight its row/column on the rulers
  ForEach Units()
    If Units()\active And Units()\id = SelectedUnitID
      selX = Units()\x : selY = Units()\y
      gx = Units()\gotoX : gy = Units()\gotoY
      Break
    EndIf
  Next
  
  ; 1. Draw Main Scrolling Viewport + Coordinate Rulers
  If IsGadget(mainCanvas) And StartDrawing(CanvasOutput(mainCanvas))
    Box(0, 0, #RULER_PX + #VIEW_W * #TILE_PX, #RULER_PX + #VIEW_H * #TILE_PX, RGB(25, 28, 36))
    
    ; Draw Top X-Axis Coordinates & Left Y-Axis Coordinates
    DrawingMode(#PB_2DDrawing_Transparent)
    For vx = 0 To #VIEW_W - 1
      mx = CamX + vx
      If mx < MapW
        If mx = selX
          txtCol = RGB(255, 255, 80)
        ElseIf mx = HoverX
          txtCol = RGB(80, 235, 255)
        Else
          txtCol = RGB(180, 190, 210)
        EndIf
        If mx < 100 Or (mx % 2 = 0) Or mx = HoverX Or mx = selX
          lbl = Str(mx)
          DrawText(ox + vx * #TILE_PX + (#TILE_PX - TextWidth(lbl)) / 2, (#RULER_PX - TextHeight(lbl)) / 2, lbl, txtCol)
        EndIf
      EndIf
    Next
    
    For vy = 0 To #VIEW_H - 1
      my = CamY + vy
      If my < MapH
        If my = selY
          txtCol = RGB(255, 255, 80)
        ElseIf my = HoverY
          txtCol = RGB(80, 235, 255)
        Else
          txtCol = RGB(180, 190, 210)
        EndIf
        lbl = Str(my)
        DrawText((#RULER_PX - TextWidth(lbl)) / 2, oy + vy * #TILE_PX + (#TILE_PX - TextHeight(lbl)) / 2, lbl, txtCol)
      EndIf
    Next
    
    ; Draw Top-Left Corner Coordinate Box
    Box(0, 0, ox - 1, oy - 1, RGB(35, 40, 52))
    If HoverX >= 0 And HoverY >= 0
      lbl = Str(HoverX)
      DrawText((ox - TextWidth(lbl)) / 2, 1, lbl, RGB(80, 235, 255))
      lbl = Str(HoverY)
      DrawText((ox - TextWidth(lbl)) / 2, oy / 2, lbl, RGB(80, 235, 255))
    Else
      DrawText(4, 5, "X/Y", RGB(120, 130, 150))
    EndIf
    
    LineXY(0, oy - 1, ox + #VIEW_W * #TILE_PX, oy - 1, RGB(70, 75, 90))
    LineXY(ox - 1, 0, ox - 1, oy + #VIEW_H * #TILE_PX, RGB(70, 75, 90))
    DrawingMode(#PB_2DDrawing_Default)
    
    ; Draw Shaded Terrain Tiles & Coastlines (offset by #RULER_PX)
    For vy = 0 To #VIEW_H - 1
      my = CamY + vy
      For vx = 0 To #VIEW_W - 1
        mx = CamX + vx
        px = ox + vx * #TILE_PX
        py = oy + vy * #TILE_PX
        If mx >= MapW Or my >= MapH
          Box(px, py, #TILE_PX, #TILE_PX, RGB(10, 10, 14))
        Else
          idx = Idx(mx, my)
          fog = FogPlayer(idx)
          If fog = #FOG_UNEXPLORED
            Box(px, py, #TILE_PX, #TILE_PX, RGB(15, 15, 20))
          Else
            shade = MapShade(idx)
            If MapTerrain(idx) = #TERRAIN_WATER
              If shade & 16
                col = RGB(42, 108, 182)
              Else
                col = RGB(22, 68, 140)
              EndIf
              If fog = #FOG_SEEN : col = RGB(Red(col) / 2, Green(col) / 2, Blue(col) / 2) : EndIf
              Box(px, py, #TILE_PX, #TILE_PX, col)
            Else
              If shade & 16
                col = RGB(44, 112, 46)
              Else
                col = RGB(60, 138, 58)
              EndIf
              beachCol = RGB(194, 178, 118)
              If fog = #FOG_SEEN
                col = RGB(Red(col) / 2, Green(col) / 2, Blue(col) / 2)
                beachCol = RGB(Red(beachCol) / 2, Green(beachCol) / 2, Blue(beachCol) / 2)
              EndIf
              Box(px, py, #TILE_PX, #TILE_PX, col)
              If shade & 1 : Box(px, py, #TILE_PX, 2, beachCol) : EndIf
              If shade & 2 : Box(px, py + #TILE_PX - 2, #TILE_PX, 2, beachCol) : EndIf
              If shade & 4 : Box(px, py, 2, #TILE_PX, beachCol) : EndIf
              If shade & 8 : Box(px + #TILE_PX - 2, py, 2, #TILE_PX, beachCol) : EndIf
            EndIf
          EndIf
        EndIf
      Next
    Next
    
    DrawingMode(#PB_2DDrawing_Transparent)
    ; Draw Cities inside viewport
    ForEach Cities()
      If Cities()\x >= CamX And Cities()\x < CamX + #VIEW_W And Cities()\y >= CamY And Cities()\y < CamY + #VIEW_H
        idx = Idx(Cities()\x, Cities()\y)
        If FogPlayer(idx) <> #FOG_UNEXPLORED
          Select Cities()\owner
            Case #OWNER_NEUTRAL : col = RGB(200, 200, 200)
            Case #OWNER_PLAYER  : col = RGB(60, 180, 255)
            Case #OWNER_AI      : col = RGB(230, 60, 60)
          EndSelect
          vx = ox + (Cities()\x - CamX) * #TILE_PX
          vy = oy + (Cities()\y - CamY) * #TILE_PX
          Box(vx + 2, vy + 2, #TILE_PX - 4, #TILE_PX - 4, col)
          If Cities()\owner = #OWNER_PLAYER
            DrawText(vx + 5, vy + 2, GetUnitLetter(Cities()\prodType), RGB(0, 0, 0))
          EndIf
        EndIf
      EndIf
    Next
    
    ; Draw Last-Known Enemy Ghost Sprites in Fog-of-War (#FOG_SEEN)
    ForEach GhostUnits()
      If GhostUnits()\x >= CamX And GhostUnits()\x < CamX + #VIEW_W And GhostUnits()\y >= CamY And GhostUnits()\y < CamY + #VIEW_H
        If FogPlayer(Idx(GhostUnits()\x, GhostUnits()\y)) = #FOG_SEEN
          vx = ox + (GhostUnits()\x - CamX) * #TILE_PX
          vy = oy + (GhostUnits()\y - CamY) * #TILE_PX
          DrawAlphaImage(ImageID(UnitSprites(GhostUnits()\type, 2)), vx + 1, vy + 1)
        EndIf
      EndIf
    Next
    
    ; Draw Active Unit Sprites inside viewport (respecting Submarine stealth)
    ForEach Units()
      If Units()\active And (Units()\transportID = 0 Or Units()\id = SelectedUnitID)
        If Units()\x >= CamX And Units()\x < CamX + #VIEW_W And Units()\y >= CamY And Units()\y < CamY + #VIEW_H
          idx = Idx(Units()\x, Units()\y)
          canSeeUnit = #False
          If Units()\owner = #OWNER_PLAYER
            canSeeUnit = #True
            spriteStyle = 0
          ElseIf FogPlayer(idx) = #FOG_VISIBLE
            If Units()\type <> #UNIT_SUBMARINE Or IsSubmarineDetected(Units()\x, Units()\y, #OWNER_PLAYER)
              canSeeUnit = #True
              spriteStyle = 1
            EndIf
          EndIf
          
          If canSeeUnit
            vx = ox + (Units()\x - CamX) * #TILE_PX
            vy = oy + (Units()\y - CamY) * #TILE_PX
            DrawAlphaImage(ImageID(UnitSprites(Units()\type, spriteStyle)), vx + 1, vy + 1)
            If Units()\id = SelectedUnitID
              DrawingMode(#PB_2DDrawing_Outlined)
              Box(vx, vy, #TILE_PX, #TILE_PX, RGB(255, 255, 255))
              DrawingMode(#PB_2DDrawing_Transparent)
            EndIf
          EndIf
        EndIf
      EndIf
    Next
    
    ; Draw Subtle Hover Cursor Outline on Hovered Tile
    If HoverX >= CamX And HoverX < CamX + #VIEW_W And HoverY >= CamY And HoverY < CamY + #VIEW_H
      DrawingMode(#PB_2DDrawing_Outlined)
      Box(ox + (HoverX - CamX) * #TILE_PX, oy + (HoverY - CamY) * #TILE_PX, #TILE_PX, #TILE_PX, RGB(80, 235, 255))
    EndIf
    
    ; Draw Go-To Route Line & Target Marker for Selected Unit
    If selX >= 0 And gx >= 0 And gy >= 0
      LineXY(ox + (selX - CamX) * #TILE_PX + #TILE_PX / 2, oy + (selY - CamY) * #TILE_PX + #TILE_PX / 2, ox + (gx - CamX) * #TILE_PX + #TILE_PX / 2, oy + (gy - CamY) * #TILE_PX + #TILE_PX / 2, RGB(0, 255, 255))
      If gx >= CamX And gx < CamX + #VIEW_W And gy >= CamY And gy < CamY + #VIEW_H
        DrawingMode(#PB_2DDrawing_Outlined)
        Box(ox + (gx - CamX) * #TILE_PX + 2, oy + (gy - CamY) * #TILE_PX + 2, #TILE_PX - 4, #TILE_PX - 4, RGB(0, 255, 255))
      EndIf
    EndIf
    
    DrawingMode(#PB_2DDrawing_Default)
    StopDrawing()
  EndIf
  
  ; 2. Draw 256x192 Minimap (dynamically scaled to MapW x MapH)
  If IsGadget(miniCanvas) And StartDrawing(CanvasOutput(miniCanvas))
    Box(0, 0, 256, 192, RGB(10, 10, 15))
    Protected scaleX.f = 256.0 / MapW
    Protected scaleY.f = 192.0 / MapH
    Protected tileW.i = MaxVal(1, Int(Round(scaleX, #PB_Round_Up)))
    Protected tileH.i = MaxVal(1, Int(Round(scaleY, #PB_Round_Up)))
    
    For my = 0 To MapH - 1
      For mx = 0 To MapW - 1
        idx = Idx(mx, my)
        fog = FogPlayer(idx)
        shade = MapShade(idx)
        If fog = #FOG_UNEXPLORED
          col = RGB(10, 10, 15)
        ElseIf MapCityID(idx) >= 0
          SelectElement(Cities(), MapCityID(idx))
          Select Cities()\owner
            Case #OWNER_NEUTRAL : col = RGB(220, 220, 220)
            Case #OWNER_PLAYER  : col = RGB(80, 200, 255)
            Case #OWNER_AI      : col = RGB(255, 60, 60)
          EndSelect
        ElseIf MapTerrain(idx) = #TERRAIN_WATER
          If shade & 16 : col = RGB(42, 108, 182) : Else : col = RGB(22, 68, 140) : EndIf
        Else
          If shade & 16 : col = RGB(44, 112, 46) : Else : col = RGB(60, 138, 58) : EndIf
        EndIf
        Box(Int(mx * scaleX), Int(my * scaleY), tileW, tileH, col)
      Next
    Next
    If selX >= 0 And gx >= 0 And gy >= 0
      LineXY(Int(selX * scaleX), Int(selY * scaleY), Int(gx * scaleX), Int(gy * scaleY), RGB(0, 255, 255))
    EndIf
    DrawingMode(#PB_2DDrawing_Outlined)
    Box(Int(CamX * scaleX), Int(CamY * scaleY), Int(#VIEW_W * scaleX), Int(#VIEW_H * scaleY), RGB(255, 255, 255))
    DrawingMode(#PB_2DDrawing_Default)
    StopDrawing()
  EndIf
EndProcedure



; --- 8-Unit City Production Dialog & Sidebar ---
Procedure OpenCityProductionDialog(cityIndex.i)
  SelectElement(Cities(), cityIndex)
  If Cities()\owner <> #OWNER_PLAYER : ProcedureReturn : EndIf
  
  Protected win.i = OpenWindow(#PB_Any, 250, 200, 290, 350, "City Production", #PB_Window_SystemMenu | #PB_Window_WindowCentered, WindowID(0))
  If win
    ; Header showing current production sprite & progress
    ImageGadget(#PB_Any, 14, 10, 18, 18, ImageID(UnitSprites(Cities()\prodType, 0)))
    TextGadget(#PB_Any,  40, 11, 238, 20, "Current: " + GetUnitName(Cities()\prodType) + " (" + Str(Cities()\prodProgress) + "/" + Str(GetBuildCost(Cities()\prodType)) + ")")
    
    ; Unit sprite legend + build buttons
    ImageGadget(#PB_Any, 14, 42,  18, 18, ImageID(UnitSprites(#UNIT_ARMY, 0)))
    ButtonGadget(101,    40, 38,  238, 26, "Army [A] (4 turns)")
    
    ImageGadget(#PB_Any, 14, 72,  18, 18, ImageID(UnitSprites(#UNIT_FIGHTER, 0)))
    ButtonGadget(102,    40, 68,  238, 26, "Fighter [F] (6 turns)")
    
    ImageGadget(#PB_Any, 14, 102, 18, 18, ImageID(UnitSprites(#UNIT_TRANSPORT, 0)))
    ButtonGadget(103,    40, 98,  238, 26, "Transport [T] (8 turns)")
    
    ImageGadget(#PB_Any, 14, 132, 18, 18, ImageID(UnitSprites(#UNIT_SUBMARINE, 0)))
    ButtonGadget(104,    40, 128, 238, 26, "Submarine [S] (8 turns)")
    
    ImageGadget(#PB_Any, 14, 162, 18, 18, ImageID(UnitSprites(#UNIT_DESTROYER, 0)))
    ButtonGadget(105,    40, 158, 238, 26, "Destroyer [D] (10 turns)")
    
    ImageGadget(#PB_Any, 14, 192, 18, 18, ImageID(UnitSprites(#UNIT_BOMBER, 0)))
    ButtonGadget(106,    40, 188, 238, 26, "Bomber [O] (12 turns)")
    
    ImageGadget(#PB_Any, 14, 222, 18, 18, ImageID(UnitSprites(#UNIT_CARRIER, 0)))
    ButtonGadget(107,    40, 218, 238, 26, "Carrier [C] (14 turns)")
    
    ImageGadget(#PB_Any, 14, 252, 18, 18, ImageID(UnitSprites(#UNIT_BATTLESHIP, 0)))
    ButtonGadget(108,    40, 248, 238, 26, "Battleship [B] (16 turns)")
    
    ImageGadget(#PB_Any, 14, 252, 18, 18, ImageID(UnitSprites(#UNIT_NAVALSEADRONE, 0)))
    ButtonGadget(109,    40, 248, 238, 26, "NavalSeaDrone [N] (8 turns)")
    
    Protected ev.i, chosen.i = 0
    Repeat
      ev = WaitWindowEvent()
      If ev = #PB_Event_Gadget And EventWindow() = win
        Select EventGadget()
          Case 101 : chosen = #UNIT_ARMY
          Case 102 : chosen = #UNIT_FIGHTER
          Case 103 : chosen = #UNIT_TRANSPORT
          Case 104 : chosen = #UNIT_SUBMARINE
          Case 105 : chosen = #UNIT_DESTROYER
          Case 106 : chosen = #UNIT_BOMBER
          Case 107 : chosen = #UNIT_CARRIER
          Case 108 : chosen = #UNIT_BATTLESHIP
          Case 109 : chosen = #UNIT_NAVALSEADRONE
        EndSelect
      EndIf
    Until ev = #PB_Event_CloseWindow Or chosen > 0
    
    If chosen > 0
      If Cities()\prodType <> chosen
        Cities()\prodType = chosen
        Cities()\prodProgress = 0
      EndIf
      LastBattleMsg = "City set to build " + GetUnitName(chosen) + " (" + Str(Cities()\prodProgress) + "/" + Str(GetBuildCost(chosen)) + " turns)."
      WriteGameLog("BUILD", "Player city #" + Str(cityIndex) + " at (" + Str(Cities()\x) + "," + Str(Cities()\y) + ") ordered to build " + GetUnitName(chosen) + ".")
    EndIf
    CloseWindow(win)
    SetActiveGadget(0)
  EndIf
EndProcedure




Procedure.s LoadFilteredLogText(showBattle.b, showCity.b, showDisc.b, showMove.b, showBuild.b, showAir.b, showTurn.b)
  Protected f.i, line.s, result.s, includeLine.b
  
  WriteCityAndUnitsInfoToLogFile()
  
  f = ReadFile(#PB_Any, LogFilePath, #PB_File_SharedRead)
  If f
    While Not Eof(f)
      line = ReadString(f)
      includeLine = #False
      If FindString(line, "[BATTLE]")
        If showBattle : includeLine = #True : EndIf
      ElseIf FindString(line, "[CITY]")
        If showCity : includeLine = #True : EndIf
      ElseIf FindString(line, "[DISCOVERY]")
        If showDisc : includeLine = #True : EndIf
      ElseIf FindString(line, "[MOVE]")
        If showMove : includeLine = #True : EndIf
      ElseIf FindString(line, "[BUILD]")
        If showBuild : includeLine = #True : EndIf
      ElseIf FindString(line, "[AIR]")
        If showAir : includeLine = #True : EndIf
      ElseIf FindString(line, "[TURN]")
        If showTurn : includeLine = #True : EndIf
      Else
        ; Always show header, START, and GAMEOVER lines
        includeLine = #True
      EndIf
      
      If includeLine
        result + line + #LF$
      EndIf
    Wend
    CloseFile(f)
  Else
    result = "(No log entries found yet.)"
  EndIf
  ProcedureReturn result
EndProcedure

Procedure OpenLogViewerDialog()
  Protected win.i = OpenWindow(#PB_Any, 150, 100, 740, 510, version + " - Game Log (" + LogFilePath + ")", #PB_Window_SystemMenu | #PB_Window_SizeGadget | #PB_Window_WindowCentered, WindowID(0))
  If win
    ; Category filter checkboxes across top bar
    Protected chkBattle.i = CheckBoxGadget(#PB_Any, 10,  10, 80, 22, "Battle")
    Protected chkCity.i   = CheckBoxGadget(#PB_Any, 95,  10, 70, 22, "City")
    Protected chkDisc.i   = CheckBoxGadget(#PB_Any, 170, 10, 95, 22, "Discovery")
    Protected chkMove.i   = CheckBoxGadget(#PB_Any, 270, 10, 75, 22, "Move")
    Protected chkBuild.i  = CheckBoxGadget(#PB_Any, 350, 10, 75, 22, "Build")
    Protected chkAir.i    = CheckBoxGadget(#PB_Any, 430, 10, 65, 22, "Air")
    Protected chkTurn.i   = CheckBoxGadget(#PB_Any, 500, 10, 75, 22, "Turn")
    Protected btnAll.i    = ButtonGadget(#PB_Any,   585, 8,  65, 24, "All")
    Protected btnClear.i  = ButtonGadget(#PB_Any,   655, 8,  75, 24, "Combat Only")
    
    ; Default all categories checked
    SetGadgetState(chkBattle, #PB_Checkbox_Checked)
    SetGadgetState(chkCity,   #PB_Checkbox_Checked)
    SetGadgetState(chkDisc,   #PB_Checkbox_Checked)
    SetGadgetState(chkMove,   #PB_Checkbox_Checked)
    SetGadgetState(chkBuild,  #PB_Checkbox_Checked)
    SetGadgetState(chkAir,    #PB_Checkbox_Checked)
    SetGadgetState(chkTurn,   #PB_Checkbox_Checked)
    
    Protected ed.i = EditorGadget(#PB_Any, 8, 38, 724, 428, #PB_Editor_ReadOnly | #PB_Editor_WordWrap)
    Protected btnRefresh.i = ButtonGadget(#PB_Any, 8, 474, 120, 28, "Refresh")
    Protected btnClose.i = ButtonGadget(#PB_Any, 612, 474, 120, 28, "Close")
    
    SetGadgetText(ed, LoadFilteredLogText(1, 1, 1, 1, 1, 1, 1))
    
    Protected ev.i, g.i, refreshNeeded.b
    Repeat
      ev = WaitWindowEvent()
      If ev = #PB_Event_SizeWindow And EventWindow() = win
        ResizeGadget(ed, 8, 38, WindowWidth(win) - 16, WindowHeight(win) - 82)
        ResizeGadget(btnRefresh, 8, WindowHeight(win) - 36, 120, 28)
        ResizeGadget(btnClose, WindowWidth(win) - 128, WindowHeight(win) - 36, 120, 28)
      ElseIf ev = #PB_Event_Gadget And EventWindow() = win
        g = EventGadget()
        refreshNeeded = #False
        
        If g = btnClose
          Break
        ElseIf g = btnAll
          SetGadgetState(chkBattle, #PB_Checkbox_Checked)
          SetGadgetState(chkCity,   #PB_Checkbox_Checked)
          SetGadgetState(chkDisc,   #PB_Checkbox_Checked)
          SetGadgetState(chkMove,   #PB_Checkbox_Checked)
          SetGadgetState(chkBuild,  #PB_Checkbox_Checked)
          SetGadgetState(chkAir,    #PB_Checkbox_Checked)
          SetGadgetState(chkTurn,   #PB_Checkbox_Checked)
          refreshNeeded = #True
        ElseIf g = btnClear
          SetGadgetState(chkBattle, #PB_Checkbox_Checked)
          SetGadgetState(chkCity,   #PB_Checkbox_Checked)
          SetGadgetState(chkDisc,   #PB_Checkbox_Unchecked)
          SetGadgetState(chkMove,   #PB_Checkbox_Unchecked)
          SetGadgetState(chkBuild,  #PB_Checkbox_Unchecked)
          SetGadgetState(chkAir,    #PB_Checkbox_Unchecked)
          SetGadgetState(chkTurn,   #PB_Checkbox_Unchecked)
          refreshNeeded = #True
        ElseIf g = chkBattle Or g = chkCity Or g = chkDisc Or g = chkMove Or g = chkBuild Or g = chkAir Or g = chkTurn Or g = btnRefresh
          refreshNeeded = #True
        EndIf
        
        If refreshNeeded
          SetGadgetText(ed, LoadFilteredLogText(GetGadgetState(chkBattle), GetGadgetState(chkCity), GetGadgetState(chkDisc), GetGadgetState(chkMove), GetGadgetState(chkBuild), GetGadgetState(chkAir), GetGadgetState(chkTurn)))
        EndIf
      EndIf
    Until ev = #PB_Event_CloseWindow And EventWindow() = win
    
    CloseWindow(win)
    SetActiveGadget(0)
  EndIf
EndProcedure



; --- Replace UpdateSidebar() in Section 11 ---
Procedure.s GetTileInspectText(tx.i, ty.i)
  If Not InBounds(tx, ty) : ProcedureReturn "Cursor: Outside map" : EndIf
  
  Protected idx.i = Idx(tx, ty)
  Protected fog.b = FogPlayer(idx)
  Protected res.s = "Cursor (" + Str(tx) + ", " + Str(ty) + "): "
  
  If fog = #FOG_UNEXPLORED
    ProcedureReturn res + "Unexplored"
  EndIf
  
  If MapTerrain(idx) = #TERRAIN_WATER
    res + "Ocean"
  Else
    res + "Land"
  EndIf
  
  Protected cID.i = MapCityID(idx)
  If cID >= 0
    SelectElement(Cities(), cID)
    Select Cities()\owner
      Case #OWNER_NEUTRAL : res + " | Neutral City"
      Case #OWNER_PLAYER  : res + " | Your City (" + GetUnitName(Cities()\prodType) + " " + Str(Cities()\prodProgress) + "/" + Str(GetBuildCost(Cities()\prodType)) + ")"
      Case #OWNER_AI      : res + " | Enemy City"
    EndSelect
  EndIf
  
  ; Check visible units on hovered tile
  ForEach Units()
    If Units()\active And Units()\transportID = 0 And Units()\x = tx And Units()\y = ty
      If Units()\owner = #OWNER_PLAYER
        res + " | Your " + GetUnitName(Units()\type) + " (HP:" + Str(Units()\hp) + ")"
        Break
      ElseIf fog = #FOG_VISIBLE
        If Units()\type <> #UNIT_SUBMARINE Or IsSubmarineDetected(tx, ty, #OWNER_PLAYER)
          res + " | Enemy " + GetUnitName(Units()\type) + " (HP:" + Str(Units()\hp) + ")"
          Break
        EndIf
      EndIf
    EndIf
  Next
  
  ; Check ghost memory if tile is in #FOG_SEEN
  If fog = #FOG_SEEN
    ForEach GhostUnits()
      If GhostUnits()\x = tx And GhostUnits()\y = ty
        res + " | Ghost: " + GetUnitName(GhostUnits()\type) + " (Turn " + Str(GhostUnits()\turnSeen) + ")"
        Break
      EndIf
    Next
  EndIf
  
  ProcedureReturn res
EndProcedure


Procedure OpenNewGameDialog(isFirstRun.b = #False)
  Protected win.i = OpenWindow(#PB_Any, 250, 200, 310, 215, "New Game Setup - Strategic CloneQuest", #PB_Window_SystemMenu | #PB_Window_WindowCentered, WindowID(0))
  If win
    TextGadget(#PB_Any, 14, 14, 280, 20, "Map Size:")
    Protected cmbSize.i = ComboBoxGadget(#PB_Any, 14, 36, 282, 26)
    AddGadgetItem(cmbSize, 0, "Small (64 x 48 - Fast Skirmish)")
    AddGadgetItem(cmbSize, 1, "Medium (96 x 64 - Balanced)")
    AddGadgetItem(cmbSize, 2, "Large (128 x 96 - Classic)")
    AddGadgetItem(cmbSize, 3, "Huge (160 x 120 - Epic War)")
    
    Select MapW
      Case 64  : SetGadgetState(cmbSize, 0)
      Case 96  : SetGadgetState(cmbSize, 1)
      Case 160 : SetGadgetState(cmbSize, 3)
      Default  : SetGadgetState(cmbSize, 2)
    EndSelect
    
    TextGadget(#PB_Any, 14, 74, 280, 20, "Difficulty Level:")
    Protected cmbDiff.i = ComboBoxGadget(#PB_Any, 14, 96, 282, 26)
    AddGadgetItem(cmbDiff, 0, "Cadet (Easy - Slower AI)")
    AddGadgetItem(cmbDiff, 1, "Commander (Normal - Standard)")
    AddGadgetItem(cmbDiff, 2, "Admiral (Hard - AI +1 City, Fast Build)")
    AddGadgetItem(cmbDiff, 3, "Grand Marshal (Brutal - AI +2 Cities, +1 HP)")
    SetGadgetState(cmbDiff, GameDifficulty)
    
    Protected btnStart.i  = ButtonGadget(#PB_Any, 14,  156, 136, 32, "Start Game")
    Protected btnCancel.i = ButtonGadget(#PB_Any, 160, 156, 136, 32, "Cancel")
    
    Protected ev.i, startConfirmed.b = #False
    Repeat
      ev = WaitWindowEvent()
      If ev = #PB_Event_Gadget And EventWindow() = win
        If EventGadget() = btnStart
          startConfirmed = #True
          Break
        ElseIf EventGadget() = btnCancel
          Break
        EndIf
      EndIf
    Until ev = #PB_Event_CloseWindow And EventWindow() = win
    
    If startConfirmed
      Protected sizeIdx.i = GetGadgetState(cmbSize)
      GameDifficulty = GetGadgetState(cmbDiff)
      CloseWindow(win)
      Select sizeIdx
        Case 0 : MapW = 64  : MapH = 48  : StartNewGame(18, 24)
        Case 1 : MapW = 96  : MapH = 64  : StartNewGame(30, 38)
        Case 2 : MapW = 128 : MapH = 96  : StartNewGame(45, 55)
        Case 3 : MapW = 160 : MapH = 120 : StartNewGame(65, 80)
      EndSelect
    Else
      CloseWindow(win)
      If isFirstRun
        MapW = 128 : MapH = 96 : GameDifficulty = #DIFF_NORMAL
        StartNewGame(45, 55)
      Else
        DrawGame(0, 2)
        SetActiveGadget(0)
      EndIf
    EndIf
  EndIf
EndProcedure



Procedure UpdateSidebar()
  Protected info.s = "Turn: " + Str(TurnNumber) + " | " + Str(MapW) + "x" + Str(MapH) + #LF$
  info + "Mode: " + GetDifficultyName(GameDifficulty) + #LF$
  info + GetTileInspectText(HoverX, HoverY) + #LF$ + #LF$

  If SelectedUnitID = -1
    info + "Status: All units moved." + #LF$ + "Press SPACE to end turn."
  Else
    ForEach Units()
      If Units()\active And Units()\id = SelectedUnitID
        info + "Selected: " + GetUnitName(Units()\type) + " [" + GetUnitLetter(Units()\type) + "]" + #LF$
        info + "Pos: (" + Str(Units()\x) + ", " + Str(Units()\y) + ")" + #LF$
        info + "Moves: " + Str(Units()\movesLeft) + "/" + Str(Units()\maxMoves) + " | Atk: " + Str(Units()\attack) + #LF$
        info + "HP: " + Str(Units()\hp) + #LF$
        If IsAirUnit(Units()\type) : info + "Fuel: " + Str(Units()\fuel) + "/" + Str(Units()\maxFuel) + #LF$ : EndIf
        If Units()\type = #UNIT_TRANSPORT : info + "Cargo: " + Str(Units()\cargo) + "/6 Armies" + #LF$ : EndIf
        If Units()\type = #UNIT_CARRIER   : info + "Cargo: " + Str(Units()\cargo) + "/8 Fighters" + #LF$ : EndIf
        If Units()\transportID > 0 : info + "[Embarked]" + #LF$ : EndIf
        If Units()\gotoX >= 0 : info + "[Go-To: (" + Str(Units()\gotoX) + "," + Str(Units()\gotoY) + ")]" + #LF$ : EndIf
        If Units()\sentry : info + "[Sentry Mode]" + #LF$ : EndIf
        Break
      EndIf
    Next
  EndIf
  SetGadgetText(1, info)
  SetGadgetText(3, "Battle & Event Log:" + #LF$ + LastBattleMsg)
EndProcedure


; --- Main Window & Event Loop (Part 1 of 2) ---
Define mapCanvasW.i = #RULER_PX + #VIEW_W * #TILE_PX
Define mapCanvasH.i = #RULER_PX + #VIEW_H * #TILE_PX
Define MapRevealStatus.s, MapButtonText.s

OpenWindow(0, 300, 100, mapCanvasW + #SIDEBAR_W + 5, mapCanvasH, version + " - PureBasic")
CanvasGadget(0, 0, 0, mapCanvasW, mapCanvasH, #PB_Canvas_Keyboard)

Define sbX.i = mapCanvasW + 4
CanvasGadget(2, sbX, 4, 256, 192)
TextGadget(1, sbX, 204, 256, 165, "")
TextGadget(3, sbX, 372, 256, 65, "")
ButtonGadget(7, sbX, 442, 256, 25, "New Game (F2)")
ButtonGadget(4, sbX, 471, 124, 25, "Save Game (F5)")
ButtonGadget(5, sbX + 132, 471, 124, 25, "Load Game (F9)")
ButtonGadget(8, sbX, 500, 148, 25, "View Full Log (L)")
ButtonGadget(9, sbX + 152, 500, 104, 25, "Sound: ON (M)")
TextGadget(6, sbX, 532, 256, 225, "Controls:" + #LF$ + "Numpad / QWEADZXC: 8-Way Move" + #LF$ + "Ctrl+Arrows (or No Unit): Pan Map" + #LF$ + "F: Center Unit | Tab: Cycle Cities" + #LF$ + "Enter: City Build | W: Skip | S: Sentry" + #LF$ + "Shift+Click: Set Go-To Destination" + #LF$ + "SPACE: End Turn | L: View Log" + #LF$ + "Left-Click: Select / Cancel Go-To" + #LF$ + "Right-Click City: Build Menu")

ButtonGadget(10, sbX, 700, 120, 25, "Map Reveal")


InitGameSounds()
InitUnitSprites()
SetActiveGadget(0)
DrawGame(0, 2)
OpenNewGameDialog(#True)
SetActiveGadget(0)
DrawGame(0, 2)

Define ev.i, rawX.i, rawY.i, mx.i, my.i, newHX.i, newHY.i, key.i, mods.i, foundUnit.b, clickedCity.i, rCity.i, panDX.i, panDY.i, movedX.i, movedY.i, didMove.b
Repeat
  ev = WaitWindowEvent()
  
  If ev = #PB_Event_Repaint
    DrawGame(0, 2)
  ElseIf ev = #PB_Event_ActivateWindow
    SetActiveGadget(0)
    DrawGame(0, 2)
  ElseIf ev = #PB_Event_Gadget
    Select EventGadget()
      Case 10
        MapButtonText =  GetGadgetText(10)
        Select MapButtonText
          Case "Map Reveal"
            MapRevealStatus.s = InputRequester("Map Status", "Do you wish to cheat and reveal the map?", "Yes")
            If MapRevealStatus = "Yes"
              SetGadgetText(10, "Map UnReveal")
              MapCheat_Flag = #True
              RevealFog(#OWNER_PLAYER, 60, 60, 60)
              ; MapCheat - make map visible
            EndIf
          Case "Map UnReveal"
            SetGadgetText(10, "Map Reveal")
            UnRevealFog(#OWNER_PLAYER, 60, 60, 60)
        EndSelect
        DrawGame(0, 2)
      Case 9 ; Sound Toggle Button
        SoundEnabled = Bool(Not SoundEnabled)
        If SoundEnabled
          SetGadgetText(9, "Sound: ON (M)")
          PlaySFX(#SFX_MOVE)
        Else
          SetGadgetText(9, "Sound: OFF (M)")
        EndIf
        SetActiveGadget(0)
        DrawGame(0, 2)
        
      Case 8 ; View Full Log Button
        OpenLogViewerDialog()
        SetActiveGadget(0)
        DrawGame(0, 2)
        
      Case 7 ; New Game Setup Dialog
        OpenNewGameDialog(#False)
        SetActiveGadget(0)
        DrawGame(0, 2)
        
      Case 4 ; Save Button
        SaveGame("strategic_conquest.sav")
        UpdateSidebar()
        SetActiveGadget(0)
        DrawGame(0, 2)
        
      Case 5 ; Load Button
        #StandardFile = "stratclone_test.sav"
        Define RequesterTitle.s = "Please choose the .SAV file to load"
        Define FilePattern.s = "SAV(*.sav)"
        Define zPattern.i = 0 
        StratClone_InputFile = OpenFileRequester(RequesterTitle, #StandardFile, FilePattern, zPattern)

        If StratClone_InputFile
          MessageRequester("Information", "You have selected the following file:" + Chr(10) + StratClone_InputFile, 0)
        Else
          MessageRequester("Information", "The requester was canceled.", 0) 
        EndIf
        
        If LoadGame(StratClone_InputFile)
          GameOver = #False
          UpdateSidebar()
        EndIf
        SetActiveGadget(0)
        DrawGame(0, 2)
        
      Case 2 ; Minimap Click -> Pan Camera
        If EventType() = #PB_EventType_LeftButtonDown
          mx = Int((GetGadgetAttribute(2, #PB_Canvas_MouseX) * MapW) / 256.0)
          my = Int((GetGadgetAttribute(2, #PB_Canvas_MouseY) * MapH) / 192.0)
          CenterCameraOn(mx, my)
          SetActiveGadget(0)
          DrawGame(0, 2)
        EndIf
      ; --- Main Window & Event Loop (Part 2 of 2) ---
      Case 0 ; Main Viewport Canvas
        Select EventType()
          Case #PB_EventType_Focus
            DrawGame(0, 2)
            
          Case #PB_EventType_MouseMove
            rawX = GetGadgetAttribute(0, #PB_Canvas_MouseX) - #RULER_PX
            rawY = GetGadgetAttribute(0, #PB_Canvas_MouseY) - #RULER_PX
            If rawX >= 0 And rawY >= 0
              newHX = CamX + (rawX / #TILE_PX)
              newHY = CamY + (rawY / #TILE_PX)
            Else
              newHX = -1 : newHY = -1
            EndIf
            If newHX <> HoverX Or newHY <> HoverY
              HoverX = newHX : HoverY = newHY
              UpdateSidebar()
              DrawGame(0, 2)
            EndIf
            
          Case #PB_EventType_MouseLeave
            If HoverX <> -1 Or HoverY <> -1
              HoverX = -1 : HoverY = -1
              UpdateSidebar()
              DrawGame(0, 2)
            EndIf
            
          Case #PB_EventType_LeftButtonDown
            SetActiveGadget(0)
            rawX = GetGadgetAttribute(0, #PB_Canvas_MouseX) - #RULER_PX
            rawY = GetGadgetAttribute(0, #PB_Canvas_MouseY) - #RULER_PX
            If rawX >= 0 And rawY >= 0 And Not GameOver
              mx = CamX + (rawX / #TILE_PX)
              my = CamY + (rawY / #TILE_PX)
              mods = GetGadgetAttribute(0, #PB_Canvas_Modifiers)
              
              If (mods & #PB_Canvas_Shift) Or (mods & #PB_Canvas_Control)
                ForEach Units()
                  If Units()\active And Units()\id = SelectedUnitID And Units()\owner = #OWNER_PLAYER
                    Units()\sentry = #False
                    Units()\gotoX = mx
                    Units()\gotoY = my
                    LastBattleMsg = GetUnitName(Units()\type) + " ordered to (" + Str(mx) + "," + Str(my) + ")."
                    ExecuteUnitGoTo(@Units())
                    CenterCameraOn(Units()\x, Units()\y)
                    Break
                  EndIf
                Next
                CheckVictoryCondition()
                SelectNextReadyUnit(#False)
              Else
                foundUnit = #False
                ForEach Units()
                  If Units()\active And Units()\owner = #OWNER_PLAYER And Units()\x = mx And Units()\y = my
                    If Units()\id <> SelectedUnitID Or Units()\gotoX >= 0 Or Units()\sentry
                      SelectedUnitID = Units()\id
                      Units()\sentry = #False
                      Units()\gotoX = -1 : Units()\gotoY = -1
                      foundUnit = #True
                      Break
                    EndIf
                  EndIf
                Next
                If Not foundUnit
                  clickedCity = MapCityID(Idx(mx, my))
                  If clickedCity >= 0
                    SelectedCityIdx = clickedCity
                    OpenCityProductionDialog(clickedCity)
                    SetActiveGadget(0)
                  EndIf
                EndIf
              EndIf
              UpdateSidebar()
              DrawGame(0, 2)
            EndIf

          Case #PB_EventType_RightButtonDown
            SetActiveGadget(0)
            rawX = GetGadgetAttribute(0, #PB_Canvas_MouseX) - #RULER_PX
            rawY = GetGadgetAttribute(0, #PB_Canvas_MouseY) - #RULER_PX
            If rawX >= 0 And rawY >= 0 And Not GameOver
              mx = CamX + (rawX / #TILE_PX)
              my = CamY + (rawY / #TILE_PX)
              rCity = MapCityID(Idx(mx, my))
              If rCity >= 0
                SelectedCityIdx = rCity
                OpenCityProductionDialog(rCity)
                SetActiveGadget(0)
                UpdateSidebar()
                DrawGame(0, 2)
              EndIf
            EndIf
            
          Case #PB_EventType_KeyDown
            key = GetGadgetAttribute(0, #PB_Canvas_Key)
            mods = GetGadgetAttribute(0, #PB_Canvas_Modifiers)
            
            If key = #PB_Shortcut_F2
              OpenNewGameDialog(#False)
              SetActiveGadget(0)
              DrawGame(0, 2)
            ElseIf key = #PB_Shortcut_F5
              SaveGame("strategic_conquest.sav")
              UpdateSidebar()
              DrawGame(0, 2)
            ElseIf key = #PB_Shortcut_F9
              If LoadGame("strategic_conquest.sav")
                GameOver = #False
                UpdateSidebar()
              EndIf
              DrawGame(0, 2)
            ElseIf key = #PB_Shortcut_L
              OpenLogViewerDialog()
              SetActiveGadget(0)
              DrawGame(0, 2)
            ElseIf key = #PB_Shortcut_M
              SoundEnabled = Bool(Not SoundEnabled)
              If SoundEnabled
                SetGadgetText(9, "Sound: ON (M)")
                PlaySFX(#SFX_MOVE)
              Else
                SetGadgetText(9, "Sound: OFF (M)")
              EndIf
              DrawGame(0, 2)
            ElseIf key = #PB_Shortcut_Tab ; Cycle through player-owned cities (Shift+Tab reverses)
              If SelectNextPlayerCity(Bool(mods & #PB_Canvas_Shift))
                PlaySFX(#SFX_MOVE)
                UpdateSidebar()
                DrawGame(0, 2)
              EndIf
            ElseIf key = #PB_Shortcut_Return And Not GameOver ; Open build menu for currently cycled/hovered city
              If SelectedCityIdx >= 0 And SelectedCityIdx < ListSize(Cities())
                SelectElement(Cities(), SelectedCityIdx)
                If Cities()\owner = #OWNER_PLAYER
                  OpenCityProductionDialog(SelectedCityIdx)
                  SetActiveGadget(0)
                  UpdateSidebar()
                  DrawGame(0, 2)
                EndIf
              EndIf
            ElseIf key = #PB_Shortcut_F ; Find / Re-center camera on selected unit
              foundUnit = #False
              ForEach Units()
                If Units()\active And Units()\id = SelectedUnitID
                  CenterCameraOn(Units()\x, Units()\y)
                  foundUnit = #True
                  Break
                EndIf
              Next
              If Not foundUnit
                ForEach Units()
                  If Units()\active And Units()\owner = #OWNER_PLAYER
                    SelectedUnitID = Units()\id
                    CenterCameraOn(Units()\x, Units()\y)
                    Break
                  EndIf
                Next
              EndIf
              UpdateSidebar()
              DrawGame(0, 2)
            Else
              panDX = 0 : panDY = 0
              Select key
                Case #PB_Shortcut_Up, #PB_Shortcut_Pad8    : panDY = -1
                Case #PB_Shortcut_Down, #PB_Shortcut_Pad2, #PB_Shortcut_X : panDY = 1
                Case #PB_Shortcut_Left, #PB_Shortcut_Pad4, #PB_Shortcut_A : panDX = -1
                Case #PB_Shortcut_Right, #PB_Shortcut_Pad6, #PB_Shortcut_D : panDX = 1
                Case #PB_Shortcut_Pad7, #PB_Shortcut_Q : panDX = -1 : panDY = -1
                Case #PB_Shortcut_Pad9, #PB_Shortcut_E : panDX =  1 : panDY = -1
                Case #PB_Shortcut_Pad1, #PB_Shortcut_Z : panDX = -1 : panDY =  1
                Case #PB_Shortcut_Pad3, #PB_Shortcut_C : panDX =  1 : panDY =  1
              EndSelect
              
              If (panDX <> 0 Or panDY <> 0) And ((mods & #PB_Canvas_Control) Or SelectedUnitID = -1 Or GameOver)
                ScrollCamera(panDX * 4, panDY * 4)
                DrawGame(0, 2)
              ElseIf Not GameOver
                If key = #PB_Shortcut_Space
                  EndPlayerTurn()
                  UpdateSidebar()
                  DrawGame(0, 2)
                ElseIf key = #PB_Shortcut_W
                  SelectNextReadyUnit(#True)
                  UpdateSidebar()
                  DrawGame(0, 2)
                ElseIf key = #PB_Shortcut_S
                  ForEach Units()
                    If Units()\active And Units()\id = SelectedUnitID
                      Units()\sentry = #True
                      Units()\gotoX = -1 : Units()\gotoY = -1
                      Break
                    EndIf
                  Next
                  SelectNextReadyUnit(#True)
                  UpdateSidebar()
                  DrawGame(0, 2)
                ElseIf panDX <> 0 Or panDY <> 0
                  didMove = #False
                  ForEach Units()
                    If Units()\active And Units()\id = SelectedUnitID
                      Units()\sentry = #False
                      Units()\gotoX = -1 : Units()\gotoY = -1
                      didMove = TryMoveUnit(@Units(), panDX, panDY)
                      movedX = Units()\x
                      movedY = Units()\y
                      Break
                    EndIf
                  Next
                  If didMove
                    CenterCameraOn(movedX, movedY)
                  EndIf
                  CheckVictoryCondition()
                  SelectNextReadyUnit(#False)
                  UpdateSidebar()
                  DrawGame(0, 2)
                EndIf
              EndIf
            EndIf
        EndSelect
    EndSelect
  EndIf
Until ev = #PB_Event_CloseWindow
; IDE Options = PureBasic 6.41 - C Backend (MacOS X - x64)
; CursorPosition = 2359
; FirstLine = 2351
; Folding = ---------
; EnableXP
; DPIAware
; Executable = Strategic_CloneQuest_20261127a.app