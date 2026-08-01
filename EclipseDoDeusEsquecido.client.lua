--[[
================================================================================================
  ECLIPSE DO DEUS ESQUECIDO
  Habilidade cinematográfica completa  —  LocalScript ÚNICO (Luau / Roblox Studio)
================================================================================================

  COMO INSTALAR
  -------------
  1. Abra o Roblox Studio.
  2. Vá em StarterPlayer > StarterPlayerScripts.
  3. Insira um LocalScript e cole TODO este código dentro dele.
  4. Rode o jogo e pressione Q (PC) ou toque no botão circular (mobile / tablet).

  CARACTERÍSTICAS
  ---------------
  * Nenhum ModuleScript, nenhum plugin, nenhum asset externo.
    (Somente texturas nativas "rbxasset://" que já vêm embutidas no motor do Roblox.)
  * Todo o espetáculo é 100% LOCAL: nada é replicado, nada é criado dentro do Workspace do jogo.
    Todos os objetos nascem dentro de uma pasta filha da Camera — eles renderizam normalmente,
    mas desaparecem sem deixar rastro e sem poluir o mundo dos outros jogadores.
  * Todas as propriedades de Lighting / Atmosphere / Clouds / GlobalWind / Sons são fotografadas
    antes e restauradas ao final (ou em caso de erro/abortamento).
  * Todas as conexões, binds de render, tweens e instâncias são registrados em um "Trove"
    (coletor de lixo manual) e destruídos ao final — zero vazamento de memória.
  * Animações contínuas usam suavização exponencial dependente de deltaTime
    ( alpha = 1 - e^(-k*dt) ), portanto ficam idênticas em 30, 60, 120 ou 240 FPS.

  ARQUITETURA (ordem das seções)
  ------------------------------
   1. Serviços e referências
   2. Configuração (tudo que você pode ajustar está aqui)
   3. Utilidades: Trove, matemática, criação de instâncias, tweens
   4. Estado global da habilidade
   5. Sistema de "céu ancorado" (objetos colossais travados no infinito)
   6. Câmera cinematográfica (dolly, órbita, FOV, camera shake por ruído Perlin)
   7. Iluminação e pós-processamento (Bloom, Blur, ColorCorrection, SunRays, DoF, Atmosphere)
   8. Áudio (silenciamento progressivo do mundo)
   9. Construção do eclipse (sol, lua negra, anel dourado, coroa)
  10. Construção das nuvens (anel giratório + véu de oclusão)
  11. Construção da entidade (olhos, chifres, cabeça, ombros, garras, asas, anéis de energia)
  12. Partículas de ambiente (cinzas, faíscas negras, poeira cósmica)
  13. Pressão divina (rochas flutuantes, tremor, raios negros, árvores balançando)
  14. O ataque (esfera de energia, feixe colossal, raios secundários)
  15. O impacto (explosão, rachaduras, detritos, colunas, ondas de choque, fragmentos)
  16. As 7 fases da cinemática
  17. Interface (botão mobile) e entrada (teclado / gamepad / toque)
  18. Inicialização e limpeza final

================================================================================================
--]]

--==============================================================================================
-- 1. SERVIÇOS E REFERÊNCIAS
--==============================================================================================

local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local TweenService       = game:GetService("TweenService")
local UserInputService   = game:GetService("UserInputService")
local Lighting           = game:GetService("Lighting")
local SoundService       = game:GetService("SoundService")
local Workspace          = game:GetService("Workspace")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera


--==============================================================================================
-- 2. CONFIGURAÇÃO
--==============================================================================================

local CONFIG = {
	--------------------------------------------------------------------- ATIVAÇÃO
	TECLA_PC          = Enum.KeyCode.Q,          -- tecla de ativação no PC
	BOTAO_GAMEPAD     = Enum.KeyCode.ButtonY,    -- botão de ativação no controle
	COOLDOWN          = 8,                       -- segundos de recarga após o fim

	--------------------------------------------------------------------- DURAÇÃO DAS FASES (s)
	T_ECLIPSE         = 8.0,   -- Fase 1 — a lua negra cobre o sol
	T_SILENCIO        = 3.0,   -- Fase 2 — o silêncio absoluto
	T_ENTIDADE        = 7.5,   -- Fase 3 — os olhos e a silhueta despertam
	T_PRESSAO         = 6.5,   -- Fase 4 — pressão divina
	T_CARGA           = 5.5,   -- Fase 5 — a esfera de energia cresce
	T_IMPACTO         = 5.0,   -- Impacto e suas consequências
	T_ENCERRAMENTO    = 7.0,   -- Fase final — tudo se desfaz

	--------------------------------------------------------------------- ESCALA CÓSMICA
	DIST_CEU          = 2600,  -- distância virtual do eclipse (studs)
	RAIO_CORONA       = 250,   -- raio do anel dourado
	RAIO_LUA          = 232,   -- raio da lua negra (menor => anel mais grosso)
	DIST_VEU          = 1350,  -- distância do véu de nuvens que esconde o corpo da entidade
	ALCANCE_OLHAR     = 90,    -- quantos studs o jogador precisa andar p/ girar os olhos ao máximo

	--------------------------------------------------------------------- CÂMERA
	FOV_PADRAO        = 70,
	FORCA_TREMOR      = 1.0,   -- multiplicador global do camera shake (0 desliga)

	--------------------------------------------------------------------- CORES
	COR_OURO          = Color3.fromRGB(255, 196,  84),
	COR_OURO_QUENTE   = Color3.fromRGB(255, 148,  32),
	COR_VAZIO         = Color3.fromRGB(  6,   5,  10),
	COR_ENTIDADE      = Color3.fromRGB(  9,   8,  14),
	COR_NUVEM         = Color3.fromRGB( 21,  20,  28),
	COR_ENERGIA       = Color3.fromRGB( 92,  26, 168),
	COR_ENERGIA_CLARA = Color3.fromRGB(186, 120, 255),
	COR_FRIA          = Color3.fromRGB( 96, 118, 176),

	--------------------------------------------------------------------- TEXTURAS NATIVAS
	-- Todas embutidas no próprio motor do Roblox — nenhum upload/asset externo é necessário.
	TEX_FUMACA        = "rbxasset://textures/particles/smoke_main.dds",
	TEX_BRILHO        = "rbxasset://textures/particles/sparkles_main.dds",
	TEX_FOGO          = "rbxasset://textures/particles/fire_main.dds",

	--------------------------------------------------------------------- OPCIONAIS
	BALANCAR_ARVORES  = true,  -- procura árvores próximas e as faz balançar (não altera o servidor)
	RAIO_BUSCA_CENARIO= 220,   -- raio de busca por árvores/objetos de cenário
}

-- Curvas de easing reutilizadas (nomes curtos para manter o código legível)
local EASE_SUAVE   = Enum.EasingStyle.Quad
local EASE_CINEMA  = Enum.EasingStyle.Sine
local EASE_IMPACTO = Enum.EasingStyle.Back
local DIR_INOUT    = Enum.EasingDirection.InOut
local DIR_OUT      = Enum.EasingDirection.Out
local DIR_IN       = Enum.EasingDirection.In


--==============================================================================================
-- 3. UTILIDADES
--==============================================================================================

------------------------------------------------------------------- 3.1 TROVE (coletor de lixo)
-- Pequeno gerenciador de ciclo de vida. Tudo que criamos é registrado aqui; ao chamar :limpar()
-- instâncias são destruídas, conexões desconectadas, tweens cancelados e funções executadas.
local Trove = {}
Trove.__index = Trove

function Trove.novo()
	return setmetatable({ _itens = {} }, Trove)
end

-- Registra e devolve o próprio item (permite encadear: local p = trove:add(criarParte{...}))
function Trove:add(item)
	table.insert(self._itens, item)
	return item
end

-- Cria e registra um sub-trove (útil para limpar apenas uma fase)
function Trove:subTrove()
	return self:add(Trove.novo())
end

function Trove:limpar()
	for i = #self._itens, 1, -1 do
		local item = self._itens[i]
		self._itens[i] = nil
		local tipo = typeof(item)
		if tipo == "Instance" then
			pcall(function() item:Destroy() end)
		elseif tipo == "RBXScriptConnection" then
			pcall(function() item:Disconnect() end)
		elseif tipo == "function" then
			pcall(item)
		elseif tipo == "thread" then
			pcall(function() task.cancel(item) end)
		elseif tipo == "table" and type(item.limpar) == "function" then
			pcall(function() item:limpar() end)
		end
	end
end

------------------------------------------------------------------- 3.2 MATEMÁTICA
local rng = Random.new()

local function aleatorio(min, max)          -- número aleatório contínuo
	return rng:NextNumber(min, max)
end

local function aleatorioSinal()             -- -1 ou 1
	return (rng:NextInteger(0, 1) == 0) and -1 or 1
end

local function clamp(v, a, b)
	return math.clamp(v, a, b)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- Suavização exponencial INDEPENDENTE de framerate.
-- "velocidade" ~= quantas vezes por segundo a distância restante é reduzida.
local function suavizar(atual, alvo, velocidade, dt)
	local alpha = 1 - math.exp(-velocidade * dt)
	return atual + (alvo - atual) * alpha
end

-- Vetor aleatório dentro de uma esfera unitária
local function vetorAleatorio()
	return Vector3.new(aleatorio(-1, 1), aleatorio(-1, 1), aleatorio(-1, 1)).Unit
end

------------------------------------------------------------------- 3.3 ESCALAR ANIMADO
-- Pequena estrutura usada pela câmera: um valor que persegue suavemente um alvo.
local function escalar(valorInicial, velocidade)
	return { valor = valorInicial, alvo = valorInicial, velocidade = velocidade }
end

local function atualizarEscalar(e, dt)
	e.valor = suavizar(e.valor, e.alvo, e.velocidade, dt)
	return e.valor
end

------------------------------------------------------------------- 3.4 CRIAÇÃO DE INSTÂNCIAS
-- Fábrica genérica: cria uma Instance, aplica propriedades e devolve.
local function criar(classe, props, pai)
	local inst = Instance.new(classe)
	for chave, valor in pairs(props or {}) do
		-- pcall protege contra propriedades inexistentes em versões antigas do motor
		pcall(function() inst[chave] = valor end)
	end
	if pai then inst.Parent = pai end
	return inst
end

-- Fábrica de partes "de efeito": sempre ancoradas, sem colisão, sem query, sem sombra.
-- Assim nada interfere na física, nos raycasts ou na performance do jogo.
local function criarParte(props, pai)
	local p = Instance.new("Part")
	p.Anchored      = true
	p.CanCollide    = false
	p.CanQuery      = false
	p.CanTouch      = false
	p.CastShadow    = false
	p.Locked        = true
	p.TopSurface    = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material      = Enum.Material.SmoothPlastic
	for chave, valor in pairs(props or {}) do
		pcall(function() p[chave] = valor end)
	end
	if pai then p.Parent = pai end
	return p
end

------------------------------------------------------------------- 3.5 TWEENS
-- Envelopa TweenService registrando o tween no trove ativo (para poder cancelar na limpeza).
local troveAtivo -- definido na seção 4; usado por "animar"

local function animar(objeto, tempo, props, estilo, direcao, atraso, repeticoes, reverter)
	local info = TweenInfo.new(
		tempo,
		estilo or EASE_CINEMA,
		direcao or DIR_INOUT,
		repeticoes or 0,
		reverter or false,
		atraso or 0
	)
	local tw = TweenService:Create(objeto, info, props)
	if troveAtivo then troveAtivo:add(tw) end
	tw:Play()
	return tw
end


--==============================================================================================
-- 4. ESTADO GLOBAL
--==============================================================================================

local estado = {
	ativo        = false,   -- cinemática em execução?
	abortar      = false,   -- pedido de interrupção (morte, saída, destruição do script)
	emCooldown   = false,

	-- Céu ancorado
	skyRot       = CFrame.identity, -- base de rotação horizontal apontando para o eclipse
	skyDir       = Vector3.yAxis,   -- direção exata (unitária) da câmera até o eclipse
	alturaEclipse= 1800,            -- altura local Y do eclipse na base do céu
	partesCeu    = {},              -- { {parte=Part, offset=CFrame, grupo=string}, ... }
	itemPorParte = {},              -- mapa Part -> item acima (acesso O(1) nas animações)
	grupos       = {},              -- { nome = {pivo=CFrame, transform=CFrame} }

	-- Referências rápidas a peças animadas
	ref          = {},

	-- Parâmetros animados por código (não por TweenService) para evitar conflito com o ancoramento
	p = {
		olhar        = Vector2.new(0, 0), -- direção suavizada do olhar (-1..1 em X e Y)
		aberturaOlho = 0,                 -- 0 = fechado, 1 = totalmente aberto
		brilhoOlho   = 0,                 -- intensidade luminosa dos olhos
		giroNuvens   = 0,                 -- ângulo do anel de nuvens
		giroAneis    = 0,                 -- ângulo dos anéis de energia
		levantarMao  = 0,                 -- 0 = braço baixo, 1 = mão erguida
		fecharMao    = 0,                 -- 0 = aberta, 1 = punho fechado
		respiracao   = 0,                 -- oscilação lenta e orgânica do corpo
		recuo        = 0,                 -- 0 = presente, 1 = recolhida nas nuvens
		congelado    = false,             -- Fase 2: tudo para de se mover
	},

	-- Fotografias para restauração
	snapLighting = {},
	snapVento    = Vector3.zero,
	snapAtmos    = nil,
	snapClouds   = nil,
	snapSons     = {},
	snapCenario  = {},

	-- Infraestrutura
	trove        = nil,   -- trove da execução atual
	troveFixo    = Trove.novo(), -- trove permanente (UI + input)
	atualizadores= {},    -- lista de funções(dt) chamadas todo frame
	pasta        = nil,   -- pasta raiz dos efeitos (filha da Camera)
	cameraEstado = nil,
}

-- Adiciona uma função de atualização por frame; devolve um "cancelador".
local function adicionarAtualizador(fn)
	table.insert(estado.atualizadores, fn)
	return function()
		local i = table.find(estado.atualizadores, fn)
		if i then table.remove(estado.atualizadores, i) end
	end
end

-- Espera que respeita o pedido de abortar (usa erro para desenrolar a corrotina com segurança).
local function esperar(tempo)
	local decorrido = 0
	while decorrido < tempo do
		if estado.abortar then error("ECLIPSE_ABORTADO", 0) end
		decorrido += RunService.RenderStepped:Wait()
	end
end

-- Personagem / raiz
local function obterPersonagem()
	local char = player.Character
	if not char then return nil, nil end
	local raiz = char:FindFirstChild("HumanoidRootPart")
	return char, raiz
end

local function posicaoJogador()
	local _, raiz = obterPersonagem()
	if raiz then return raiz.Position end
	return camera.CFrame.Position
end


--==============================================================================================
-- 5. SISTEMA DE CÉU ANCORADO
--==============================================================================================
--[[
  O truque para fazer a entidade parecer "centenas de vezes maior que qualquer montanha":
  ela não vive no mundo — ela vive num sistema de coordenadas travado na posição da câmera.

  Todo frame, cada peça recebe:
        CFrame = ancora * pivoDoGrupo * transformDoGrupo * offsetLocal

  * ancora           = posição da câmera + rotação horizontal fixa em direção ao sol
  * pivoDoGrupo      = onde aquele "membro" fica no céu (constante)
  * transformDoGrupo = animação daquele membro (girar cabeça, erguer braço, girar nuvens...)
  * offsetLocal      = posição da peça dentro do membro (constante)

  Como o conjunto acompanha a câmera, NÃO existe paralaxe ao andar: exatamente o que acontece
  com objetos astronômicos reais. O cérebro do jogador interpreta isso como "isso é
  inconcebivelmente grande e inconcebivelmente distante".
--]]

-- Cria/obtém um grupo animável
local function definirGrupo(nome, pivo)
	estado.grupos[nome] = { pivo = pivo, transform = CFrame.identity }
	return estado.grupos[nome]
end

-- Registra uma peça no sistema de céu
local function registrarNoCeu(parte, offset, grupo)
	local item = { parte = parte, offset = offset, grupo = grupo or "raiz" }
	table.insert(estado.partesCeu, item)
	estado.itemPorParte[parte] = item
	return parte
end

-- Altera o offset local de uma peça já registrada (usado pelas animações procedurais)
local function definirOffset(parte, novoOffset)
	local item = estado.itemPorParte[parte]
	if item then item.offset = novoOffset end
end

-- Atalho: cria uma peça já registrada no céu
local function criarParteCeu(props, offset, grupo, pai)
	local p = criarParte(props, pai or estado.pasta)
	registrarNoCeu(p, offset, grupo)
	return p
end

-- Converte coordenadas locais do céu para coordenadas do mundo (usado pelo feixe de ataque)
local function ceuParaMundo(cframeLocal)
	local ancora = CFrame.new(camera.CFrame.Position) * estado.skyRot
	return ancora * cframeLocal
end

-- Devolve o CFrame de mundo atual de um grupo (ex.: a mão que dispara)
local function cframeMundoDoGrupo(nome, offsetExtra)
	local g = estado.grupos[nome]
	if not g then return ceuParaMundo(CFrame.identity) end
	return ceuParaMundo(g.pivo * g.transform * (offsetExtra or CFrame.identity))
end

-- Atualização por frame de todas as peças do céu
local function atualizarCeu()
	local ancora = CFrame.new(camera.CFrame.Position) * estado.skyRot
	local grupos = estado.grupos
	for _, item in ipairs(estado.partesCeu) do
		local parte = item.parte
		if parte.Parent then
			local g = grupos[item.grupo]
			if g then
				parte.CFrame = ancora * g.pivo * g.transform * item.offset
			else
				parte.CFrame = ancora * item.offset
			end
		end
	end
end

-- Escolhe uma hora do dia em que o sol esteja bem posicionado e calcula a base do céu.
local function prepararCeu()
	local melhorHora, melhorNota = Lighting.ClockTime, -math.huge
	for hora = 6, 18, 0.25 do
		Lighting.ClockTime = hora
		local d = Lighting:GetSunDirection()
		-- Preferimos o sol a ~35°-40° de elevação: alto o bastante para dominar o céu,
		-- baixo o bastante para o jogador vê-lo sem precisar olhar para cima.
		local nota = -math.abs(d.Y - 0.60)
		if nota > melhorNota then
			melhorNota, melhorHora = nota, hora
		end
	end
	Lighting.ClockTime = melhorHora

	local sol = Lighting:GetSunDirection()
	local horizontal = Vector3.new(sol.X, 0, sol.Z)
	if horizontal.Magnitude < 0.05 then
		horizontal = Vector3.new(0, 0, -1) -- caso extremo: sol a pino
	else
		horizontal = horizontal.Unit
	end

	estado.skyRot = CFrame.lookAt(Vector3.zero, horizontal)
	local tanElev = sol.Y / math.max(0.05, Vector3.new(sol.X, 0, sol.Z).Magnitude)
	estado.alturaEclipse = CONFIG.DIST_CEU * math.clamp(tanElev, 0.35, 1.1)
	estado.skyDir = (estado.skyRot * Vector3.new(0, estado.alturaEclipse, -CONFIG.DIST_CEU)).Unit
end


--==============================================================================================
-- 6. CÂMERA CINEMATOGRÁFICA
--==============================================================================================
--[[
  A câmera é controlada por um único bind de render de prioridade alta (roda DEPOIS da câmera
  padrão do Roblox). Ela funciona em dois modos:

  * modo "livre"    : o jogador continua com o controle normal; nós apenas somamos o tremor.
  * modo "dirigida" : assumimos o controle total (dolly, órbita, olhar para o céu).

  Todos os parâmetros são escalares suavizados — nada "pula", tudo desliza.
--]]

local function criarCamera()
	local c = {
		modo      = "livre",
		pivo      = posicaoJogador(),
		distancia = escalar(12,  1.2),   -- distância da câmera ao personagem
		altura    = escalar(3,   1.2),   -- altura relativa
		orbita    = escalar(0,   0.35),  -- ângulo de órbita (rad) ao redor do jogador
		olharCeu  = escalar(0,   0.9),   -- 0 = olha o personagem, 1 = olha a entidade
		fov       = escalar(CONFIG.FOV_PADRAO, 2.0),
		tremor    = escalar(0,   3.5),   -- intensidade do camera shake
		semente   = aleatorio(0, 1000),
	}
	estado.cameraEstado = c
	return c
end

-- Calcula o deslocamento de tremor usando ruído Perlin (math.noise) — suave e sem repetição
-- perceptível, muito superior a random puro (que "pisca").
local function deslocamentoTremor(intensidade, tempo, semente)
	if intensidade <= 0.0005 then return CFrame.identity end
	local f = 3.2 -- frequência base
	local nx = math.noise(tempo * f,        semente,       0.0)
	local ny = math.noise(tempo * f + 100,  semente,       1.0)
	local nz = math.noise(tempo * f + 200,  semente,       2.0)
	local rx = math.noise(tempo * f * 1.7,  semente + 5.0, 3.0)
	local ry = math.noise(tempo * f * 1.9,  semente + 6.0, 4.0)
	local rz = math.noise(tempo * f * 1.3,  semente + 7.0, 5.0)
	local a = intensidade * CONFIG.FORCA_TREMOR
	return CFrame.new(nx * a * 0.9, ny * a * 0.9, nz * a * 0.5)
		* CFrame.Angles(rx * a * 0.012, ry * a * 0.012, rz * a * 0.02)
end

local function atualizarCamera(dt)
	local c = estado.cameraEstado
	if not c then return end
	camera = Workspace.CurrentCamera

	-- 1) Suaviza todos os parâmetros
	local dist   = atualizarEscalar(c.distancia, dt)
	local alt    = atualizarEscalar(c.altura,    dt)
	local orb    = atualizarEscalar(c.orbita,    dt)
	local blend  = atualizarEscalar(c.olharCeu,  dt)
	local fov    = atualizarEscalar(c.fov,       dt)
	local tremor = atualizarEscalar(c.tremor,    dt)

	-- 2) Alvo (cabeça do personagem), também suavizado para eliminar microtremores da animação
	local alvo = posicaoJogador() + Vector3.new(0, 2.2, 0)
	c.pivo = c.pivo:Lerp(alvo, 1 - math.exp(-6 * dt))

	-- 3) CFrame base
	local base
	if c.modo == "dirigida" then
		-- Posicionamos a câmera do lado OPOSTO ao eclipse, para que, ao levantar o olhar,
		-- o personagem e a entidade fiquem enquadrados no mesmo eixo.
		local dirH = (estado.skyRot * CFrame.Angles(0, orb, 0)).LookVector
		local pos  = c.pivo - dirH * dist + Vector3.new(0, alt, 0)
		local paraPersonagem = CFrame.lookAt(pos, c.pivo)
		local paraOCeu       = CFrame.lookAt(pos, pos + estado.skyDir)
		base = paraPersonagem:Lerp(paraOCeu, clamp(blend, 0, 1)) -- interpolação esférica
		camera.CameraType = Enum.CameraType.Scriptable
	else
		base = camera.CFrame -- respeita o controle do jogador
	end

	-- 4) Tremor + aplicação
	camera.CFrame       = base * deslocamentoTremor(tremor, os.clock(), c.semente)
	camera.FieldOfView  = fov
end

-- Assume o controle da câmera de forma suave
local function assumirCamera()
	local c = estado.cameraEstado
	c.modo = "dirigida"
	camera.CameraType = Enum.CameraType.Scriptable
end

-- Devolve o controle ao jogador
local function devolverCamera()
	local c = estado.cameraEstado
	if c then c.modo = "livre" end
	camera.CameraType    = Enum.CameraType.Custom
	camera.FieldOfView   = CONFIG.FOV_PADRAO
	local char = player.Character
	local hum  = char and char:FindFirstChildOfClass("Humanoid")
	if hum then camera.CameraSubject = hum end
end

-- Golpe seco de tremor (usado no impacto)
local function pancadaDeTremor(intensidade, decaimento)
	local c = estado.cameraEstado
	if not c then return end
	c.tremor.valor = intensidade
	c.tremor.alvo  = 0
	c.tremor.velocidade = decaimento or 1.6
end


--==============================================================================================
-- 7. ILUMINAÇÃO E PÓS-PROCESSAMENTO
--==============================================================================================

local CHAVES_LIGHTING = {
	"Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "GeographicLatitude",
	"ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale", "EnvironmentSpecularScale",
	"ExposureCompensation", "FogColor", "FogEnd", "FogStart", "GlobalShadows", "ShadowSoftness",
}

local function fotografarAmbiente()
	-- Lighting
	estado.snapLighting = {}
	for _, chave in ipairs(CHAVES_LIGHTING) do
		pcall(function() estado.snapLighting[chave] = Lighting[chave] end)
	end

	-- Vento global
	pcall(function() estado.snapVento = Workspace.GlobalWind end)

	-- Atmosphere existente (se houver, guardamos suas propriedades; senão criaremos a nossa)
	local atmos = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmos then
		estado.snapAtmos = {
			inst = atmos, criada = false,
			Density = atmos.Density, Offset = atmos.Offset, Color = atmos.Color,
			Decay = atmos.Decay, Glare = atmos.Glare, Haze = atmos.Haze,
		}
	else
		atmos = criar("Atmosphere", { Density = 0.28, Offset = 0.1, Glare = 0, Haze = 0 }, Lighting)
		estado.snapAtmos = { inst = atmos, criada = true }
	end

	-- Nuvens volumétricas nativas do Terrain
	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		estado.snapClouds = {
			inst = clouds, criada = false,
			Cover = clouds.Cover, Density = clouds.Density,
			Color = clouds.Color, Enabled = clouds.Enabled,
		}
	else
		local ok, nova = pcall(function()
			return criar("Clouds", { Cover = 0.35, Density = 0.05, Enabled = true }, Workspace.Terrain)
		end)
		if ok and nova then
			estado.snapClouds = { inst = nova, criada = true }
		end
	end
end

local function restaurarAmbiente()
	for chave, valor in pairs(estado.snapLighting) do
		pcall(function() Lighting[chave] = valor end)
	end
	pcall(function() Workspace.GlobalWind = estado.snapVento end)

	local a = estado.snapAtmos
	if a and a.inst and a.inst.Parent then
		if a.criada then
			a.inst:Destroy()
		else
			pcall(function()
				a.inst.Density = a.Density; a.inst.Offset = a.Offset; a.inst.Color = a.Color
				a.inst.Decay   = a.Decay;   a.inst.Glare  = a.Glare;  a.inst.Haze  = a.Haze
			end)
		end
	end

	local n = estado.snapClouds
	if n and n.inst and n.inst.Parent then
		if n.criada then
			n.inst:Destroy()
		else
			pcall(function()
				n.inst.Cover = n.Cover; n.inst.Density = n.Density
				n.inst.Color = n.Color; n.inst.Enabled = n.Enabled
			end)
		end
	end
end

-- Cria todos os efeitos de pós-processamento (destruídos automaticamente pelo trove)
local function criarPosProcessamento()
	local fx = {}
	fx.bloom = estado.trove:add(criar("BloomEffect", {
		Name = "Eclipse_Bloom", Intensity = 0.2, Size = 24, Threshold = 1.4,
	}, Lighting))

	fx.blur = estado.trove:add(criar("BlurEffect", {
		Name = "Eclipse_Blur", Size = 0,
	}, Lighting))

	fx.cor = estado.trove:add(criar("ColorCorrectionEffect", {
		Name = "Eclipse_Color", Brightness = 0, Contrast = 0, Saturation = 0,
		TintColor = Color3.fromRGB(255, 255, 255),
	}, Lighting))

	fx.raios = estado.trove:add(criar("SunRaysEffect", {
		Name = "Eclipse_SunRays", Intensity = 0.05, Spread = 0.6,
	}, Lighting))

	fx.profundidade = estado.trove:add(criar("DepthOfFieldEffect", {
		Name = "Eclipse_DoF", FarIntensity = 0, NearIntensity = 0,
		FocusDistance = 20, InFocusRadius = 200,
	}, Lighting))

	estado.ref.fx = fx
	return fx
end


--==============================================================================================
-- 8. ÁUDIO — O MUNDO EMUDECE
--==============================================================================================

-- Coleta todos os sons audíveis e guarda seus volumes originais.
local function fotografarSons()
	estado.snapSons = {}
	local contador = 0
	for _, raiz in ipairs({ SoundService, Workspace }) do
		for _, obj in ipairs(raiz:GetDescendants()) do
			if obj:IsA("Sound") and obj.Playing and obj.Volume > 0 then
				table.insert(estado.snapSons, { som = obj, volume = obj.Volume })
				contador += 1
				if contador >= 200 then break end -- proteção contra mundos gigantescos
			end
		end
		if contador >= 200 then break end
	end
	pcall(function()
		estado.snapSons.reverbOriginal = SoundService.AmbientReverb
	end)
end

-- Desliga o mundo aos poucos: é o "vácuo" que antecede a chegada da entidade.
local function silenciarMundo(duracao)
	for _, dados in ipairs(estado.snapSons) do
		if dados.som and dados.som.Parent then
			animar(dados.som, duracao, { Volume = 0 }, EASE_CINEMA, DIR_IN)
		end
	end
	pcall(function() SoundService.AmbientReverb = Enum.ReverbType.Hangar end)
end

local function devolverSons(duracao)
	for _, dados in ipairs(estado.snapSons) do
		if dados.som and dados.som.Parent then
			animar(dados.som, duracao, { Volume = dados.volume }, EASE_CINEMA, DIR_OUT)
		end
	end
	pcall(function()
		SoundService.AmbientReverb = estado.snapSons.reverbOriginal or Enum.ReverbType.NoReverb
	end)
end


--==============================================================================================
-- 9. O ECLIPSE — SOL, LUA NEGRA E ANEL DOURADO
--==============================================================================================
--[[
  Composição em três camadas (todas discos = Part com Shape = Cylinder vistos de frente):

     [ coroa dourada exterior ]  raio 1.55x — brilho difuso, Neon, quase transparente
     [ anel dourado           ]  raio 1.00x — o famoso "anel de fogo"
     [ lua negra              ]  raio 0.93x — desliza sobre o sol durante 8 segundos

  A lua entra pela lateral e termina perfeitamente centralizada: totalidade.
--]]

-- Cria um disco voltado para a câmera. O eixo de um Cylinder é o X local,
-- então giramos 90° em Y para alinhá-lo com o eixo de visão (-Z).
local ROT_DISCO = CFrame.Angles(0, math.rad(90), 0)

local function criarDisco(raio, espessura, cor, material, transparencia, offset, grupo)
	return criarParteCeu({
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(espessura, raio * 2, raio * 2),
		Color        = cor,
		Material     = material,
		Transparency = transparencia,
	}, offset * ROT_DISCO, grupo)
end

local function construirEclipse()
	local D  = CONFIG.DIST_CEU
	local EY = estado.alturaEclipse

	definirGrupo("eclipse", CFrame.new(0, EY, -D))
	definirGrupo("lua",     CFrame.new(0, EY, -D))

	-- Halo externo difuso (a "atmosfera" do sol)
	local halo = criarDisco(CONFIG.RAIO_CORONA * 2.6, 2, CONFIG.COR_OURO, Enum.Material.Neon,
		0.94, CFrame.new(0, 0, -40), "eclipse")

	-- Coroa solar
	local coroa = criarDisco(CONFIG.RAIO_CORONA * 1.35, 2, CONFIG.COR_OURO_QUENTE, Enum.Material.Neon,
		0.78, CFrame.new(0, 0, -30), "eclipse")

	-- O disco solar propriamente dito (fica quase branco no início)
	local sol = criarDisco(CONFIG.RAIO_CORONA, 3, Color3.fromRGB(255, 244, 214), Enum.Material.Neon,
		0, CFrame.new(0, 0, -20), "eclipse")

	-- A lua negra: começa fora de quadro, à esquerda e acima
	local lua = criarDisco(CONFIG.RAIO_LUA, 6, CONFIG.COR_VAZIO, Enum.Material.SmoothPlastic,
		0, CFrame.new(0, 0, 0), "lua")
	lua.CastShadow = false

	-- Luz do próprio eclipse (ilumina levemente o mundo com tom dourado, depois esfria)
	local luzEclipse = estado.trove:add(criar("PointLight", {
		Brightness = 0, Range = 60, Color = CONFIG.COR_OURO, Shadows = false,
	}, sol))

	estado.ref.eclipse = {
		halo = halo, coroa = coroa, sol = sol, lua = lua, luz = luzEclipse,
	}

	-- Posição inicial da lua: deslocada, fora do sol
	estado.grupos["lua"].transform = CFrame.new(-CONFIG.RAIO_CORONA * 3.4, CONFIG.RAIO_CORONA * 1.1, -10)
end

-- Anima a passagem da lua sobre o sol ao longo de "duracao" segundos.
local function animarEclipse(duracao)
	local inicio = os.clock()
	local partida = estado.grupos["lua"].transform
	local cancelar
	cancelar = adicionarAtualizador(function()
		local t = clamp((os.clock() - inicio) / duracao, 0, 1)
		-- Easing customizado: a lua acelera no meio e "assenta" no fim (movimento orbital).
		local e = t * t * (3 - 2 * t)            -- smoothstep
		e = e ^ 0.92                              -- leve antecipação
		estado.grupos["lua"].transform = partida:Lerp(CFrame.new(0, 0, -10), e)
		if t >= 1 then cancelar() end
	end)
	estado.trove:add(cancelar)
end


--==============================================================================================
-- 10. AS NUVENS
--==============================================================================================
--[[
  Duas camadas:
  A) Anel de nuvens que gira lentamente ao redor do eclipse (grupo "anelNuvens").
  B) Véu frontal, mais próximo da câmera, que corta a entidade pela metade —
     é ele que garante a regra sagrada: ELA NUNCA APARECE POR COMPLETO.
--]]

local function construirNuvens()
	local D  = CONFIG.DIST_CEU
	local EY = estado.alturaEclipse

	definirGrupo("anelNuvens", CFrame.new(0, EY, -D - 120))
	definirGrupo("veu",        CFrame.new(0, EY * 0.42, -CONFIG.DIST_VEU))

	local nuvensAnel = {}
	local total = 26
	for i = 1, total do
		local ang  = (i / total) * math.pi * 2
		local raio = aleatorio(430, 900)
		local tam  = Vector3.new(aleatorio(280, 620), aleatorio(70, 150), aleatorio(220, 460))
		local p = criarParteCeu({
			Size         = tam,
			Color        = CONFIG.COR_NUVEM,
			Material     = Enum.Material.SmoothPlastic,
			Transparency = aleatorio(0.32, 0.62),
			Shape        = Enum.PartType.Block,
		}, CFrame.new(math.cos(ang) * raio, math.sin(ang) * raio * 0.55, aleatorio(-140, 140))
			* CFrame.Angles(aleatorio(-0.4, 0.4), aleatorio(-1, 1), aleatorio(-0.3, 0.3)), "anelNuvens")
		p.Transparency = 1 -- começam invisíveis; surgem durante a Fase 1
		table.insert(nuvensAnel, { parte = p, alvo = aleatorio(0.30, 0.60) })
	end

	-- Véu frontal — banda horizontal de nuvens densas
	local veu = {}
	for i = 1, 18 do
		local x = lerp(-2400, 2400, (i - 1) / 17) + aleatorio(-160, 160)
		local p = criarParteCeu({
			Size         = Vector3.new(aleatorio(420, 780), aleatorio(260, 460), aleatorio(200, 380)),
			Color        = CONFIG.COR_NUVEM,
			Material     = Enum.Material.SmoothPlastic,
			Transparency = 1,
			Shape        = Enum.PartType.Block,
		}, CFrame.new(x, aleatorio(-180, 60), aleatorio(-120, 120))
			* CFrame.Angles(aleatorio(-0.2, 0.2), aleatorio(-0.6, 0.6), aleatorio(-0.2, 0.2)), "veu")
		table.insert(veu, { parte = p, alvo = aleatorio(0.05, 0.22) })
	end

	estado.ref.nuvens = { anel = nuvensAnel, veu = veu }

	-- Rotação contínua do anel + deriva lenta do véu (respeita o congelamento da Fase 2)
	estado.trove:add(adicionarAtualizador(function(dt)
		if estado.p.congelado then return end
		estado.p.giroNuvens += dt * 0.055
		estado.grupos["anelNuvens"].transform = CFrame.Angles(0, 0, estado.p.giroNuvens)
		local t = os.clock()
		estado.grupos["veu"].transform = CFrame.new(math.sin(t * 0.11) * 60, math.sin(t * 0.17) * 18, 0)
	end))
end

-- Faz as nuvens aparecerem (ou desaparecerem) suavemente
local function revelarNuvens(duracao, mostrar)
	local n = estado.ref.nuvens
	if not n then return end
	for _, item in ipairs(n.anel) do
		animar(item.parte, duracao, { Transparency = mostrar and item.alvo or 1 },
			EASE_CINEMA, DIR_INOUT, aleatorio(0, duracao * 0.35))
	end
	for _, item in ipairs(n.veu) do
		animar(item.parte, duracao, { Transparency = mostrar and item.alvo or 1 },
			EASE_CINEMA, DIR_INOUT, aleatorio(0, duracao * 0.35))
	end
end


--==============================================================================================
-- 11. A ENTIDADE
--==============================================================================================
--[[
  Anatomia (tudo em coordenadas locais do céu, em studs):

        chifres  \      |      /  chifres
                  \  cabeça  /
              [olho]      [olho]        <- neon, nunca piscam, seguem o jogador
                 ombros colossais
      garra ................. garra     <- agarradas na linha das nuvens
             asas negras (6) atrás de tudo
                anéis de energia girando

  Nada disso é "completo": os membros nascem atrás do véu e das nuvens do anel. O jogador
  monta a criatura na própria imaginação — que é sempre mais assustadora que a geometria.
--]]

local function construirEntidade()
	local D  = CONFIG.DIST_CEU
	local EY = estado.alturaEclipse
	local corpo = CONFIG.COR_ENTIDADE

	-- Pivôs dos membros ------------------------------------------------------------------
	definirGrupo("cabeca",     CFrame.new(0, EY - 60,  -D - 520))
	definirGrupo("olhoEsq",    CFrame.new(-330, EY - 210, -D - 300))
	definirGrupo("olhoDir",    CFrame.new( 330, EY - 210, -D - 300))
	definirGrupo("ombros",     CFrame.new(0, EY - 900, -D - 700))
	definirGrupo("asas",       CFrame.new(0, EY - 520, -D - 1000))
	definirGrupo("garraEsq",   CFrame.new(-1500, EY * 0.42 + 120, -CONFIG.DIST_VEU - 80))
	definirGrupo("garraDir",   CFrame.new( 1500, EY * 0.42 + 120, -CONFIG.DIST_VEU - 80))
	definirGrupo("maoAtaque",  CFrame.new( 1150, EY * 0.42 - 200, -CONFIG.DIST_VEU - 260))
	definirGrupo("aneis",      CFrame.new(0, EY - 260, -D - 600))

	local ref = {}

	------------------------------------------------------------------ CABEÇA (silhueta)
	-- Massa craniana montada com blocos achatados e sobrepostos: lida como silhueta,
	-- nunca como "um monte de caixas", porque está quase preta contra o céu.
	local blocosCabeca = {
		{ Vector3.new(1150, 620, 420), CFrame.new(0, 0, 0) },
		{ Vector3.new( 900, 520, 380), CFrame.new(0, -260, 90)  * CFrame.Angles(0.12, 0, 0) },
		{ Vector3.new( 620, 420, 340), CFrame.new(0, -520, 150) * CFrame.Angles(0.25, 0, 0) },
		{ Vector3.new(1000, 300, 380), CFrame.new(0,  240, -40) * CFrame.Angles(-0.1, 0, 0) },
		{ Vector3.new( 700, 260, 320), CFrame.new(-520, 60, -60) * CFrame.Angles(0, 0.3, 0.25) },
		{ Vector3.new( 700, 260, 320), CFrame.new( 520, 60, -60) * CFrame.Angles(0, -0.3, -0.25) },
	}
	ref.cabeca = {}
	for _, dados in ipairs(blocosCabeca) do
		local p = criarParteCeu({
			Size = dados[1], Color = corpo, Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
		}, dados[2], "cabeca")
		table.insert(ref.cabeca, p)
	end

	------------------------------------------------------------------ CHIFRES
	-- Cada chifre é uma sequência de segmentos que afinam e curvam: seis ao todo.
	ref.chifres = {}
	local function construirChifre(baseCF, segmentos, comprimento, curva, espessura)
		local cf = baseCF
		for i = 1, segmentos do
			local t = i / segmentos
			local esp = espessura * (1 - t * 0.82)
			local comp = comprimento / segmentos
			cf = cf * CFrame.Angles(curva, 0, 0) * CFrame.new(0, comp * 0.5, 0)
			local p = criarParteCeu({
				Size = Vector3.new(esp, comp * 1.08, esp),
				Color = corpo, Material = Enum.Material.Slate, Transparency = 1,
			}, cf, "cabeca")
			table.insert(ref.chifres, p)
			cf = cf * CFrame.new(0, comp * 0.5, 0)
		end
	end
	-- Par principal (enorme, emoldurando o eclipse)
	construirChifre(CFrame.new(-430, 240, 40) * CFrame.Angles(-0.25, 0, 0.55), 9, 1500, -0.075, 190)
	construirChifre(CFrame.new( 430, 240, 40) * CFrame.Angles(-0.25, 0, -0.55), 9, 1500, -0.075, 190)
	-- Par secundário (menor, mais aberto)
	construirChifre(CFrame.new(-620, 60, -60) * CFrame.Angles(-0.1, 0, 1.05), 7, 900, -0.06, 120)
	construirChifre(CFrame.new( 620, 60, -60) * CFrame.Angles(-0.1, 0, -1.05), 7, 900, -0.06, 120)
	-- Par posterior (quase escondido nas nuvens)
	construirChifre(CFrame.new(-240, 330, -140) * CFrame.Angles(-0.5, 0, 0.22), 6, 760, -0.05, 95)
	construirChifre(CFrame.new( 240, 330, -140) * CFrame.Angles(-0.5, 0, -0.22), 6, 760, -0.05, 95)

	------------------------------------------------------------------ OLHOS
	-- Cada olho: esclera neon (amêndoa achatada) + brilho externo + íris + pupila fenda.
	-- As "pálpebras" são dois blocos escuros que descem/sobem para abrir e fechar.
	local function construirOlho(grupo, lado)
		local o = {}

		o.brilho = criarDisco(330, 3, CONFIG.COR_OURO, Enum.Material.Neon, 1,
			CFrame.new(0, 0, 120), grupo)

		o.esclera = criarParteCeu({
			Shape = Enum.PartType.Ball, Size = Vector3.new(420, 210, 60),
			Color = Color3.fromRGB(255, 214, 128), Material = Enum.Material.Neon, Transparency = 1,
		}, CFrame.new(0, 0, 100), grupo)

		o.iris = criarParteCeu({
			Shape = Enum.PartType.Ball, Size = Vector3.new(180, 150, 40),
			Color = CONFIG.COR_OURO_QUENTE, Material = Enum.Material.Neon, Transparency = 1,
		}, CFrame.new(0, 0, 118), grupo)

		-- Pupila em fenda vertical — a marca de um predador
		o.pupila = criarParteCeu({
			Size = Vector3.new(38, 132, 30), Color = CONFIG.COR_VAZIO,
			Material = Enum.Material.SmoothPlastic, Transparency = 1,
		}, CFrame.new(0, 0, 132), grupo)

		o.palpebraSup = criarParteCeu({
			Size = Vector3.new(520, 220, 90), Color = corpo,
			Material = Enum.Material.SmoothPlastic, Transparency = 1,
		}, CFrame.new(0, 210, 110), grupo)

		o.palpebraInf = criarParteCeu({
			Size = Vector3.new(520, 220, 90), Color = corpo,
			Material = Enum.Material.SmoothPlastic, Transparency = 1,
		}, CFrame.new(0, -210, 110), grupo)

		o.luz = estado.trove:add(criar("PointLight", {
			Brightness = 0, Range = 60, Color = CONFIG.COR_OURO, Shadows = false,
		}, o.esclera))

		o.lado = lado
		return o
	end

	ref.olhoEsq = construirOlho("olhoEsq", -1)
	ref.olhoDir = construirOlho("olhoDir",  1)

	------------------------------------------------------------------ OMBROS
	ref.ombros = {}
	for _, dados in ipairs({
		{ Vector3.new(1400, 520, 620), CFrame.new(-1250, -120, 0) * CFrame.Angles(0, 0,  0.22) },
		{ Vector3.new(1400, 520, 620), CFrame.new( 1250, -120, 0) * CFrame.Angles(0, 0, -0.22) },
		{ Vector3.new(1500, 700, 700), CFrame.new(0, -320, -120) },
		{ Vector3.new( 900, 900, 520), CFrame.new(-1900, -420, -60) * CFrame.Angles(0, 0, 0.5) },
		{ Vector3.new( 900, 900, 520), CFrame.new( 1900, -420, -60) * CFrame.Angles(0, 0, -0.5) },
	}) do
		local p = criarParteCeu({
			Size = dados[1], Color = corpo, Material = Enum.Material.SmoothPlastic, Transparency = 1,
		}, dados[2], "ombros")
		table.insert(ref.ombros, p)
	end

	------------------------------------------------------------------ ASAS
	-- Seis asas parcialmente abertas, feitas de "penas" longas e finas em leque.
	ref.asas = {}
	local function construirAsa(ladoX, alturaBase, anguloBase, comprimento, penas)
		for i = 1, penas do
			local t = (i - 1) / (penas - 1)
			local ang = anguloBase + t * 0.85 * ladoX
			local comp = comprimento * (1 - t * 0.35)
			local cf = CFrame.new(ladoX * 500, alturaBase, -aleatorio(0, 200))
				* CFrame.Angles(0, 0, ang)
				* CFrame.new(ladoX * comp * 0.5, 0, 0)
				* CFrame.Angles(aleatorio(-0.05, 0.05), 0, 0)
			local p = criarParteCeu({
				Size = Vector3.new(comp, aleatorio(90, 180), aleatorio(60, 120)),
				Color = corpo, Material = Enum.Material.SmoothPlastic, Transparency = 1,
			}, cf, "asas")
			table.insert(ref.asas, { parte = p, fase = aleatorio(0, math.pi * 2), base = cf })
		end
	end
	construirAsa(-1,  260,  0.55, 2000, 6)
	construirAsa( 1,  260, -0.55, 2000, 6)
	construirAsa(-1, -160,  0.15, 1700, 5)
	construirAsa( 1, -160, -0.15, 1700, 5)
	construirAsa(-1, -560, -0.35, 1400, 5)
	construirAsa( 1, -560,  0.35, 1400, 5)

	------------------------------------------------------------------ GARRAS
	-- Dedos colossais curvados sobre a linha das nuvens: ela literalmente segura o céu.
	ref.garras = {}
	ref.dedosAtaque = {} -- falanges da mão que dispara (usadas para fechar o punho)
	local function construirGarra(grupo, ladoX)
		-- palma
		local palma = criarParteCeu({
			Size = Vector3.new(760, 300, 520), Color = corpo,
			Material = Enum.Material.SmoothPlastic, Transparency = 1,
		}, CFrame.new(0, 0, 0) * CFrame.Angles(0.2, 0, 0), grupo)
		table.insert(ref.garras, palma)
		-- cinco dedos, cada um com 4 falanges que se curvam para a frente
		for d = 1, 5 do
			local offsetX = lerp(-280, 280, (d - 1) / 4) * ladoX
			local cf = CFrame.new(offsetX, -60, 210) * CFrame.Angles(0.15 * d, 0, 0)
			for f = 1, 4 do
				local esp = 130 - f * 20
				local comp = 260 - f * 35
				cf = cf * CFrame.Angles(0.34, 0, 0) * CFrame.new(0, 0, comp * 0.5)
				local p = criarParteCeu({
					Size = Vector3.new(esp, esp, comp),
					Color = corpo, Material = Enum.Material.Slate, Transparency = 1,
				}, cf, grupo)
				table.insert(ref.garras, p)
				if grupo == "maoAtaque" then
					-- guardamos as falanges da mão de ataque para poder fechar o punho depois
					-- (peso maior nas pontas: a garra curva a partir da base)
					table.insert(ref.dedosAtaque, { parte = p, base = cf, peso = 0.4 + f * 0.25 })
				end
				cf = cf * CFrame.new(0, 0, comp * 0.5)
			end
		end
	end
	construirGarra("garraEsq",  1)
	construirGarra("garraDir", -1)
	construirGarra("maoAtaque", -1) -- a mão que executará o ataque

	------------------------------------------------------------------ ANÉIS DE ENERGIA
	-- Halos gigantes girando atrás da criatura (só aparecem na Fase 4).
	ref.aneis = {}
	for i = 1, 4 do
		-- IMPORTANTE: nenhum eixo de uma Part pode passar de 2048 studs, então o raio máximo
		-- de um disco é 1024. A sensação de "colossal" vem da distância, não do número.
		local raio = 400 + i * 150
		local anelExterno = criarDisco(raio, 8, CONFIG.COR_ENERGIA_CLARA, Enum.Material.Neon, 1,
			CFrame.new(0, 0, i * -160), "aneis")
		local buraco = criarDisco(raio * 0.965, 12, CONFIG.COR_VAZIO, Enum.Material.SmoothPlastic, 1,
			CFrame.new(0, 0, i * -160 + 8), "aneis")
		table.insert(ref.aneis, { anel = anelExterno, buraco = buraco, velocidade = (i % 2 == 0) and 0.08 or -0.055 })
	end

	estado.ref.entidade = ref

	-------------------------------------------------------------------------------------
	-- ATUALIZAÇÃO POR FRAME DA ENTIDADE
	-------------------------------------------------------------------------------------
	local origemJogador = posicaoJogador()
	estado.trove:add(adicionarAtualizador(function(dt)
		local p = estado.p
		local t = os.clock()

		----------------------------------------------------------------- 1) OLHAR
		-- A entidade acompanha o jogador com uma precisão desconfortável: combinamos
		-- (a) deslocamento real do jogador em relação ao ponto de invocação e
		-- (b) para onde o jogador está olhando (ela sabe quando você desvia o olhar).
		local pos = posicaoJogador()
		local delta = pos - origemJogador
		local direita = estado.skyRot.RightVector
		local frente  = estado.skyRot.LookVector

		local alvoX = clamp(delta:Dot(direita) / CONFIG.ALCANCE_OLHAR, -1, 1)
		local alvoY = clamp((delta:Dot(frente) * 0.5 + delta.Y * 1.5) / CONFIG.ALCANCE_OLHAR, -1, 1)

		local olharCam = camera.CFrame.LookVector
		alvoX = clamp(alvoX + olharCam:Dot(direita) * 0.45, -1.2, 1.2)
		alvoY = clamp(alvoY - olharCam.Y * 0.5, -1.2, 1.2)

		if not p.congelado then
			-- suavização exponencial: o olhar desliza, nunca "trava" (independe do FPS)
			local a = 1 - math.exp(-3.2 * dt)
			p.olhar = p.olhar:Lerp(Vector2.new(alvoX, alvoY), a)
		end

		----------------------------------------------------------------- 2) RESPIRAÇÃO / RECUO
		if not p.congelado then
			p.respiracao = math.sin(t * 0.34) * 0.5 + math.sin(t * 0.13) * 0.5
		end
		local recuo = p.recuo
		local desloc = CFrame.new(0, -140 * recuo, -1500 * recuo)

		----------------------------------------------------------------- 3) CABEÇA
		-- A cabeça acompanha o olhar num décimo da amplitude: sutil, mas o cérebro percebe.
		estado.grupos["cabeca"].transform = desloc
			* CFrame.Angles(
				-p.olhar.Y * 0.045 + p.respiracao * 0.004,
				-p.olhar.X * 0.060 + p.respiracao * 0.003,
				p.olhar.X * 0.018)

		estado.grupos["ombros"].transform = desloc * CFrame.new(0, p.respiracao * 26, 0)
			* CFrame.Angles(0, -p.olhar.X * 0.02, 0)
		estado.grupos["asas"].transform   = desloc * CFrame.new(0, p.respiracao * 40, 0)
		estado.grupos["garraEsq"].transform = CFrame.new(0, p.respiracao * 14 - 300 * recuo, 0)
		estado.grupos["garraDir"].transform = CFrame.new(0, -p.respiracao * 14 - 300 * recuo, 0)

		----------------------------------------------------------------- 4) OLHOS
		-- Pupila e íris deslizam dentro da esclera; as pálpebras controlam a abertura.
		local abertura = p.aberturaOlho
		for _, olho in ipairs({ ref.olhoEsq, ref.olhoDir }) do
			local grupoNome = (olho == ref.olhoEsq) and "olhoEsq" or "olhoDir"
			estado.grupos[grupoNome].transform = desloc
				* CFrame.Angles(-p.olhar.Y * 0.05, -p.olhar.X * 0.07, 0)

			-- deslocamento da íris/pupila (limitado ao interior do olho)
			local dx = p.olhar.X * 88
			local dy = p.olhar.Y * 40
			for _, item in ipairs(estado.partesCeu) do
				if item.parte == olho.iris then
					item.offset = CFrame.new(dx, dy, 118)
				elseif item.parte == olho.pupila then
					item.offset = CFrame.new(dx * 1.06, dy * 1.06, 132)
				elseif item.parte == olho.palpebraSup then
					item.offset = CFrame.new(0, 110 + 190 * abertura, 110)
				elseif item.parte == olho.palpebraInf then
					item.offset = CFrame.new(0, -110 - 190 * abertura, 110)
				end
			end

			-- Brilho: pulsa devagar, como uma brasa viva. NUNCA pisca.
			local pulso = 0.82 + 0.18 * math.sin(t * 1.15 + (olho.lado * 0.4))
			local intensidade = p.brilhoOlho * pulso
			olho.esclera.Transparency = 1 - intensidade
			olho.iris.Transparency    = 1 - intensidade
			olho.pupila.Transparency  = 1 - intensidade
			olho.brilho.Transparency  = 1 - intensidade * 0.55
			olho.luz.Brightness       = intensidade * 6
			olho.brilho.Size = Vector3.new(3, 660 + 90 * math.sin(t * 0.9), 660 + 90 * math.sin(t * 0.9))
		end

		----------------------------------------------------------------- 5) ASAS
		if not p.congelado then
			for _, dados in ipairs(ref.asas) do
				local onda = math.sin(t * 0.42 + dados.fase) * 0.028
				definirOffset(dados.parte, dados.base * CFrame.Angles(onda, onda * 0.6, 0))
			end
		end

		----------------------------------------------------------------- 5b) O PUNHO SE FECHA
		-- Cada falange gira sobre o próprio centro: as garras se recolhem sobre a energia.
		if p.fecharMao > 0.001 then
			for _, d in ipairs(ref.dedosAtaque) do
				definirOffset(d.parte, d.base * CFrame.Angles(0.42 * p.fecharMao * d.peso, 0, 0))
			end
		end

		----------------------------------------------------------------- 6) ANÉIS DE ENERGIA
		if not p.congelado then
			p.giroAneis += dt
			estado.grupos["aneis"].transform =
				CFrame.Angles(0.22, 0, p.giroAneis * 0.06) * CFrame.Angles(p.giroAneis * 0.02, 0, 0)
		end

		----------------------------------------------------------------- 7) MÃO DE ATAQUE
		-- Ergue-se lentamente e depois fecha o punho.
		local erguer = p.levantarMao
		estado.grupos["maoAtaque"].transform =
			CFrame.new(0, 900 * erguer - 300 * recuo, 260 * erguer)
			* CFrame.Angles(-1.15 * erguer, 0, 0.25 * erguer)
	end))
end

-- Faz a silhueta materializar-se (ou dissolver-se) nas nuvens
local function revelarSilhueta(duracao, mostrar)
	local ref = estado.ref.entidade
	if not ref then return end
	local function fade(lista, alvo, atrasoMax)
		for _, p in ipairs(lista) do
			local parte = (typeof(p) == "Instance") and p or p.parte
			if parte then
				animar(parte, duracao, { Transparency = alvo }, EASE_CINEMA, DIR_INOUT,
					aleatorio(0, atrasoMax))
			end
		end
	end
	local alvo = mostrar and 0.12 or 1
	fade(ref.cabeca,  alvo,            duracao * 0.25)
	fade(ref.chifres, alvo,            duracao * 0.45)
	fade(ref.ombros,  mostrar and 0.20 or 1, duracao * 0.5)
	fade(ref.asas,    mostrar and 0.28 or 1, duracao * 0.7)
	fade(ref.garras,  mostrar and 0.10 or 1, duracao * 0.4)
end

-- Mostra/esconde os anéis de energia da Fase 4
local function revelarAneis(duracao, mostrar)
	local ref = estado.ref.entidade
	if not ref then return end
	for i, dados in ipairs(ref.aneis) do
		animar(dados.anel,   duracao, { Transparency = mostrar and 0.35 or 1 },
			EASE_CINEMA, DIR_INOUT, i * 0.18)
		animar(dados.buraco, duracao, { Transparency = mostrar and 0.0 or 1 },
			EASE_CINEMA, DIR_INOUT, i * 0.18)
	end
end


--==============================================================================================
-- 12. PARTÍCULAS DE AMBIENTE
--==============================================================================================
--[[
  Cinzas caem, faíscas negras sobem. Os emissores ficam numa peça invisível que segue o jogador,
  garantindo que o efeito exista onde quer que ele esteja — sem custo de emissores espalhados.
--]]

local function construirAmbiente()
	local emissorPai = estado.trove:add(criarParte({
		Size = Vector3.new(24, 24, 24), Transparency = 1,
	}, estado.pasta))

	-- CINZAS: caem devagar, giram, morrem no ar
	local cinzas = estado.trove:add(criar("ParticleEmitter", {
		Name = "Cinzas",
		Texture = CONFIG.TEX_FUMACA,
		Color = ColorSequence.new(Color3.fromRGB(78, 74, 70), Color3.fromRGB(30, 28, 30)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.4, 0.55),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.35),
			NumberSequenceKeypoint.new(0.8, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(5, 9),
		Rate = 0,
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(-180, 180),
		RotSpeed = NumberRange.new(-40, 40),
		Acceleration = Vector3.new(0, -3.2, 0),
		Drag = 1.4,
		EmissionDirection = Enum.NormalId.Bottom,
		LightEmission = 0,
		LockedToPart = false,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	}, emissorPai))
	pcall(function() cinzas.Shape = Enum.ParticleEmitterShape.Box end)

	-- FAÍSCAS NEGRAS: sobem do chão, brilham em roxo profundo
	local faiscas = estado.trove:add(criar("ParticleEmitter", {
		Name = "FaiscasNegras",
		Texture = CONFIG.TEX_BRILHO,
		Color = ColorSequence.new(CONFIG.COR_ENERGIA, Color3.fromRGB(16, 4, 30)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 0.42),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(2.2, 4.5),
		Rate = 0,
		Speed = NumberRange.new(6, 18),
		SpreadAngle = Vector2.new(25, 25),
		Acceleration = Vector3.new(0, 3.5, 0),
		Drag = 0.8,
		LightEmission = 0.85,
		LightInfluence = 0,
		EmissionDirection = Enum.NormalId.Top,
	}, emissorPai))

	-- POEIRA CÓSMICA: partículas escuras atravessando o céu na horizontal (Fase 4)
	local poeira = estado.trove:add(criar("ParticleEmitter", {
		Name = "PoeiraCosmica",
		Texture = CONFIG.TEX_FUMACA,
		Color = ColorSequence.new(Color3.fromRGB(12, 10, 18)),
		Size = NumberSequence.new(2.4),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(3, 5),
		Rate = 0,
		Speed = NumberRange.new(60, 130),
		SpreadAngle = Vector2.new(8, 8),
		LightEmission = 0,
		Acceleration = Vector3.new(0, -1, 0),
	}, emissorPai))

	-- Luz escura pulsante: um foco frio que "suja" tudo ao redor do jogador.
	-- (Luz negra não existe em renderizadores; simulamos com uma luz fria de brilho baixo
	--  somada a um ColorCorrection muito escuro — o cérebro lê como escuridão pulsante.)
	local luzPulsante = estado.trove:add(criar("PointLight", {
		Brightness = 0, Range = 55, Color = CONFIG.COR_FRIA, Shadows = true,
	}, emissorPai))

	estado.ref.ambiente = {
		pai = emissorPai, cinzas = cinzas, faiscas = faiscas,
		poeira = poeira, luz = luzPulsante,
	}

	-- O emissor segue o jogador; a poeira aponta para a direção do vento.
	estado.trove:add(adicionarAtualizador(function(dt)
		local pos = posicaoJogador()
		emissorPai.CFrame = CFrame.new(pos + Vector3.new(0, 26, 0))
		local t = os.clock()
		-- pulsação lenta e ameaçadora
		if not estado.p.congelado then
			luzPulsante.Brightness = luzPulsante:GetAttribute("Alvo") or luzPulsante.Brightness
			local alvo = (luzPulsante:GetAttribute("Base") or 0)
			luzPulsante.Brightness = alvo * (0.55 + 0.45 * math.sin(t * 1.4))
		end
	end))
	luzPulsante:SetAttribute("Base", 0)
end

-- Liga/desliga a emissão suavemente (Rate é animado para não "cortar")
local function ajustarAmbiente(duracao, cinzasRate, faiscasRate, poeiraRate, luzBase)
	local a = estado.ref.ambiente
	if not a then return end
	animar(a.cinzas,  duracao, { Rate = cinzasRate },  EASE_CINEMA, DIR_INOUT)
	animar(a.faiscas, duracao, { Rate = faiscasRate }, EASE_CINEMA, DIR_INOUT)
	animar(a.poeira,  duracao, { Rate = poeiraRate },  EASE_CINEMA, DIR_INOUT)
	a.luz:SetAttribute("Base", luzBase or 0)
end


--==============================================================================================
-- 13. PRESSÃO DIVINA
--==============================================================================================

-- 13.1 Rochas que se desprendem do chão e ficam suspensas, desafiando a gravidade.
local function criarRochasFlutuantes(quantidade)
	local base = posicaoJogador()
	local rochas = {}
	for i = 1, quantidade do
		local ang  = aleatorio(0, math.pi * 2)
		local raio = aleatorio(14, 90)
		local origem = base + Vector3.new(math.cos(ang) * raio, aleatorio(-2.5, 0.5), math.sin(ang) * raio)
		local tam = aleatorio(1.2, 5.5)
		local p = estado.trove:add(criarParte({
			Size = Vector3.new(tam * aleatorio(0.7, 1.4), tam, tam * aleatorio(0.7, 1.4)),
			Color = Color3.fromRGB(46, 43, 48),
			Material = Enum.Material.Slate,
			CFrame = CFrame.new(origem) * CFrame.Angles(aleatorio(-3, 3), aleatorio(-3, 3), aleatorio(-3, 3)),
			Transparency = 1,
		}, estado.pasta))
		animar(p, 0.8, { Transparency = 0 }, EASE_CINEMA, DIR_OUT, aleatorio(0, 1.2))
		table.insert(rochas, {
			parte = p,
			origem = origem,
			altura = aleatorio(4, 22),
			fase = aleatorio(0, math.pi * 2),
			giro = Vector3.new(aleatorio(-0.4, 0.4), aleatorio(-0.6, 0.6), aleatorio(-0.4, 0.4)),
			subida = 0,
		})
	end

	-- Elas sobem, giram e vibram — como se a gravidade tivesse desistido.
	estado.trove:add(adicionarAtualizador(function(dt)
		if estado.p.congelado then return end
		local t = os.clock()
		for _, r in ipairs(rochas) do
			r.subida = suavizar(r.subida, 1, 0.55, dt)
			local flutuar = math.sin(t * 1.1 + r.fase) * 1.4
			local tremor  = Vector3.new(
				math.noise(t * 6, r.fase, 0) * 0.35,
				math.noise(t * 6, r.fase, 1) * 0.35,
				math.noise(t * 6, r.fase, 2) * 0.35)
			r.parte.CFrame = CFrame.new(r.origem + Vector3.new(0, r.altura * r.subida + flutuar, 0) + tremor)
				* CFrame.Angles(r.giro.X * t, r.giro.Y * t, r.giro.Z * t)
		end
	end))

	estado.ref.rochas = rochas
	return rochas
end

-- 13.2 Raios negros que rasgam as nuvens (efeito recorrente da Fase 4)
-- Um "raio" é uma polilinha de segmentos com jitter — leitura muito mais orgânica que uma reta.
local function criarSegmento(a, b, espessura, cor, material, pai)
	local delta = b - a
	local comp  = delta.Magnitude
	if comp < 0.01 then return nil end
	local p = criarParte({
		Shape = Enum.PartType.Cylinder,
		Size  = Vector3.new(math.min(comp, 2000), espessura, espessura),
		Color = cor,
		Material = material or Enum.Material.Neon,
		CFrame = CFrame.lookAt(a + delta * 0.5, b) * ROT_DISCO,
	}, pai or estado.pasta)
	return p
end

-- Desenha um raio entre dois pontos e o dissolve sozinho.
local function desenharRaio(inicio, fim, opcoes)
	opcoes = opcoes or {}
	if not estado.pasta or not estado.trove then return {} end -- a cinemática já terminou
	local segmentos  = opcoes.segmentos  or 10
	local desvio     = opcoes.desvio     or 60
	local espessura  = opcoes.espessura  or 4
	local cor        = opcoes.cor        or CONFIG.COR_ENERGIA_CLARA
	local vida       = opcoes.vida       or 0.35
	local ramos      = opcoes.ramos      or 0

	local pasta = criar("Folder", { Name = "Raio" }, estado.pasta)
	if estado.trove then estado.trove:add(pasta) end

	local pontos = { inicio }
	local direcao = (fim - inicio)
	for i = 1, segmentos - 1 do
		local t = i / segmentos
		local ponto = inicio + direcao * t
		-- o desvio é máximo no meio do trajeto e zero nas extremidades
		local peso = math.sin(t * math.pi)
		pontos[#pontos + 1] = ponto + vetorAleatorio() * desvio * peso
	end
	pontos[#pontos + 1] = fim

	local partes = {}
	for i = 1, #pontos - 1 do
		-- Núcleo brilhante
		local nucleo = criarSegmento(pontos[i], pontos[i + 1], espessura, cor, Enum.Material.Neon, pasta)
		if nucleo then table.insert(partes, nucleo) end
		-- Halo externo (mais grosso, mais transparente)
		local halo = criarSegmento(pontos[i], pontos[i + 1], espessura * 3.4, cor, Enum.Material.Neon, pasta)
		if halo then halo.Transparency = 0.75; table.insert(partes, halo) end
	end

	-- Ramificações secundárias
	for _ = 1, ramos do
		local idx = rng:NextInteger(2, math.max(2, #pontos - 1))
		local origem = pontos[idx]
		local destino = origem + vetorAleatorio() * aleatorio(desvio * 2, desvio * 6)
			+ Vector3.new(0, -aleatorio(0, desvio * 3), 0)
		local sub = criarSegmento(origem, destino, espessura * 0.55, cor, Enum.Material.Neon, pasta)
		if sub then table.insert(partes, sub) end
	end

	-- Dissolução automática
	for _, p in ipairs(partes) do
		animar(p, vida, { Transparency = 1 }, Enum.EasingStyle.Quart, DIR_IN)
	end
	task.delay(vida + 0.15, function()
		if pasta and pasta.Parent then pasta:Destroy() end
	end)
	return partes
end

-- 13.3 Tempestade de raios nas nuvens (roda em segundo plano durante uma fase)
local function iniciarTempestade(intensidade)
	local rodando = true
	local thread = task.spawn(function()
		while rodando and not estado.abortar do
			task.wait(aleatorio(0.25, 1.1) / math.max(intensidade, 0.05))
			if estado.p.congelado then continue end
			-- Origem alta e distante, destino ainda no céu: são raios ENTRE nuvens.
			local base = camera.CFrame.Position
			local dir  = estado.skyRot * CFrame.Angles(0, aleatorio(-0.9, 0.9), 0)
			local a = base + dir.LookVector * aleatorio(700, 1500) + Vector3.new(0, aleatorio(340, 900), 0)
			local b = a + dir.RightVector * aleatorio(-500, 500) + Vector3.new(0, aleatorio(-260, 120), 0)
			desenharRaio(a, b, {
				segmentos = 12, desvio = 55, espessura = aleatorio(2.5, 6),
				cor = CONFIG.COR_ENERGIA_CLARA, vida = aleatorio(0.18, 0.4), ramos = 3,
			})
			-- Cada raio dá um leve "flash" no pós-processamento
			local fx = estado.ref.fx
			if fx then
				local b0 = fx.bloom.Intensity
				animar(fx.bloom, 0.08, { Intensity = b0 + 0.7 }, EASE_SUAVE, DIR_OUT)
				task.delay(0.1, function()
					if fx.bloom.Parent then
						animar(fx.bloom, 0.45, { Intensity = b0 }, EASE_SUAVE, DIR_OUT)
					end
				end)
			end
		end
	end)
	estado.trove:add(function() rodando = false end)
	estado.trove:add(thread)
	return function() rodando = false end
end

-- 13.4 Cenário reagindo: árvores balançam violentamente (apenas visual e local)
local function balancarCenario()
	if not CONFIG.BALANCAR_ARVORES then return end
	local centro = posicaoJogador()
	local alvos = {}
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Anchored then
			local nome = string.lower(obj.Name)
			local nomePai = obj.Parent and string.lower(obj.Parent.Name) or ""
			local ehVegetacao =
				string.find(nome, "tree") or string.find(nome, "arvore") or string.find(nome, "árvore")
				or string.find(nome, "leaf") or string.find(nome, "leaves") or string.find(nome, "folha")
				or string.find(nome, "bush") or string.find(nome, "arbusto")
				or string.find(nomePai, "tree") or string.find(nomePai, "arvore")
			if ehVegetacao and (obj.Position - centro).Magnitude < CONFIG.RAIO_BUSCA_CENARIO then
				table.insert(alvos, { parte = obj, base = obj.CFrame, fase = aleatorio(0, math.pi * 2) })
				if #alvos >= 120 then break end
			end
		end
	end
	if #alvos == 0 then return end

	estado.snapCenario = alvos
	local forca = { valor = 0, alvo = 1, velocidade = 0.9 }
	estado.trove:add(adicionarAtualizador(function(dt)
		atualizarEscalar(forca, dt)
		if estado.p.congelado then forca.valor = suavizar(forca.valor, 0, 6, dt) end
		local t = os.clock()
		for _, a in ipairs(alvos) do
			if a.parte.Parent then
				local osc = math.sin(t * 3.1 + a.fase) * 0.055 + math.noise(t * 2.2, a.fase) * 0.045
				a.parte.CFrame = a.base * CFrame.Angles(osc * forca.valor, osc * 0.3 * forca.valor, osc * 0.7 * forca.valor)
			end
		end
	end))
	-- restauração
	estado.trove:add(function()
		for _, a in ipairs(alvos) do
			if a.parte and a.parte.Parent then a.parte.CFrame = a.base end
		end
	end)
end


--==============================================================================================
-- 14. O ATAQUE
--==============================================================================================

-- 14.1 Esfera de energia crescendo sobre a palma (peça ancorada no grupo "maoAtaque")
local function construirEsferaDeEnergia()
	local nucleo = criarParteCeu({
		Shape = Enum.PartType.Ball, Size = Vector3.one * 10,
		Color = CONFIG.COR_ENERGIA, Material = Enum.Material.Neon, Transparency = 1,
	}, CFrame.new(0, 520, 320), "maoAtaque")

	local casca = criarParteCeu({
		Shape = Enum.PartType.Ball, Size = Vector3.one * 12,
		Color = CONFIG.COR_VAZIO, Material = Enum.Material.Neon, Transparency = 1,
	}, CFrame.new(0, 520, 320), "maoAtaque")

	local luz = estado.trove:add(criar("PointLight", {
		Brightness = 0, Range = 60, Color = CONFIG.COR_ENERGIA_CLARA, Shadows = false,
	}, nucleo))

	local particulas = estado.trove:add(criar("ParticleEmitter", {
		Texture = CONFIG.TEX_BRILHO,
		Color = ColorSequence.new(CONFIG.COR_ENERGIA_CLARA, CONFIG.COR_ENERGIA),
		Size = NumberSequence.new(80),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(0.8, 1.6),
		Rate = 0,
		Speed = NumberRange.new(-260, -120), -- velocidade negativa = a energia é SUGADA para dentro
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
	}, nucleo))

	estado.ref.esfera = { nucleo = nucleo, casca = casca, luz = luz, particulas = particulas }

	-- Pulsação interna da esfera
	estado.trove:add(adicionarAtualizador(function()
		local t = os.clock()
		local pulso = 1 + 0.05 * math.sin(t * 6.5)
		casca.Size = nucleo.Size * 1.22 * pulso
	end))
end

-- 14.2 Carregamento: a esfera cresce até um tamanho absurdo
local function carregarEsfera(duracao, tamanhoFinal)
	local e = estado.ref.esfera
	if not e then return end
	e.nucleo.Transparency = 0.05
	e.casca.Transparency  = 0.72
	animar(e.nucleo, duracao, { Size = Vector3.one * tamanhoFinal }, Enum.EasingStyle.Exponential, DIR_IN)
	animar(e.luz,    duracao, { Brightness = 14, Range = 60 }, EASE_CINEMA, DIR_IN)
	animar(e.particulas, duracao * 0.4, { Rate = 90 }, EASE_CINEMA, DIR_OUT)
end

-- 14.3 O disparo: o feixe colossal
local function dispararFeixe(pontoImpacto)
	local e = estado.ref.esfera
	local origem = cframeMundoDoGrupo("maoAtaque", CFrame.new(0, 520, 320)).Position

	-- A esfera implode na palma antes de virar feixe
	if e then
		animar(e.nucleo, 0.18, { Size = Vector3.one * 40, Transparency = 0.2 }, EASE_IMPACTO, DIR_IN)
		animar(e.casca,  0.18, { Size = Vector3.one * 46, Transparency = 1 }, EASE_IMPACTO, DIR_IN)
		animar(e.particulas, 0.15, { Rate = 0 })
		task.delay(0.2, function()
			if e.nucleo.Parent then e.nucleo.Transparency = 1 end
			if e.luz.Parent then e.luz.Brightness = 0 end
		end)
	end

	task.wait(0.2)

	------------------------------------------------------------------ O FEIXE
	-- Como uma Part não pode exceder 2048 studs, o feixe é fatiado em segmentos.
	local pastaFeixe = estado.trove:add(criar("Folder", { Name = "Feixe" }, estado.pasta))
	local delta = pontoImpacto - origem
	local comprimento = delta.Magnitude
	local direcao = delta.Unit
	local fatias = math.ceil(comprimento / 1600)
	local segmentos = {}

	for i = 1, fatias do
		local a = origem + direcao * (comprimento * (i - 1) / fatias)
		local b = origem + direcao * (comprimento * i / fatias)
		-- três camadas concêntricas: núcleo branco, corpo roxo, aura negra
		local nucleo = criarSegmento(a, b, 26, Color3.fromRGB(240, 226, 255), Enum.Material.Neon, pastaFeixe)
		local corpo  = criarSegmento(a, b, 78, CONFIG.COR_ENERGIA_CLARA,      Enum.Material.Neon, pastaFeixe)
		local aura   = criarSegmento(a, b, 190, CONFIG.COR_ENERGIA,           Enum.Material.Neon, pastaFeixe)
		if corpo then corpo.Transparency = 0.25 end
		if aura  then aura.Transparency  = 0.68 end
		for _, s in ipairs({ nucleo, corpo, aura }) do
			if s then
				s.Size = Vector3.new(s.Size.X, 0.1, 0.1) -- nasce infinitamente fino
				table.insert(segmentos, s)
			end
		end
	end

	-- Expansão explosiva do feixe (de fio de cabelo a coluna de destruição em 0.12s)
	local espessuras = { 26, 78, 190 }
	for i, s in ipairs(segmentos) do
		local alvo = espessuras[((i - 1) % 3) + 1]
		animar(s, 0.12, { Size = Vector3.new(s.Size.X, alvo, alvo) }, Enum.EasingStyle.Exponential, DIR_OUT)
	end

	-- Rasga as nuvens: as nuvens do véu se afastam violentamente do feixe
	local n = estado.ref.nuvens
	if n then
		for _, item in ipairs(n.veu) do
			animar(item.parte, 0.5, { Transparency = math.min(1, item.alvo + 0.55) }, EASE_SUAVE, DIR_OUT)
			task.delay(1.6, function()
				if item.parte.Parent then
					animar(item.parte, 1.4, { Transparency = item.alvo }, EASE_CINEMA, DIR_INOUT)
				end
			end)
		end
	end

	-- Ilumina o mapa inteiro
	local fx = estado.ref.fx
	if fx then
		animar(fx.cor,   0.12, { Brightness = 0.45, Contrast = 0.6 }, EASE_SUAVE, DIR_OUT)
		animar(fx.bloom, 0.12, { Intensity = 4.5, Size = 56, Threshold = 0.55 }, EASE_SUAVE, DIR_OUT)
	end

	-- Dezenas de raios secundários orbitando o feixe
	task.spawn(function()
		for _ = 1, 34 do
			if estado.abortar then return end
			local t = aleatorio(0.08, 0.95)
			local centro = origem + direcao * (comprimento * t)
			local destino = centro + vetorAleatorio() * aleatorio(60, 320)
			desenharRaio(centro, destino, {
				segmentos = 7, desvio = 22, espessura = aleatorio(2, 7),
				cor = CONFIG.COR_ENERGIA_CLARA, vida = aleatorio(0.2, 0.5), ramos = 2,
			})
			task.wait(aleatorio(0.01, 0.05))
		end
	end)

	-- Guardamos referência para desfazer o feixe depois do impacto
	estado.ref.feixe = { pasta = pastaFeixe, segmentos = segmentos }
	return segmentos
end

local function dissolverFeixe(duracao)
	local f = estado.ref.feixe
	if not f then return end
	for _, s in ipairs(f.segmentos) do
		if s.Parent then
			animar(s, duracao, { Transparency = 1, Size = Vector3.new(s.Size.X, 0.1, 0.1) },
				Enum.EasingStyle.Quart, DIR_IN)
		end
	end
	task.delay(duracao + 0.2, function()
		if f.pasta and f.pasta.Parent then f.pasta:Destroy() end
	end)
end


--==============================================================================================
-- 15. O IMPACTO
--==============================================================================================

-- Encontra o chão logo abaixo de um ponto (ignora todos os nossos efeitos e o personagem).
local function encontrarChao(pontoAcima)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filtro = { estado.pasta }
	local char = player.Character
	if char then table.insert(filtro, char) end
	params.FilterDescendantsInstances = filtro
	params.IgnoreWater = false

	local resultado = Workspace:Raycast(pontoAcima + Vector3.new(0, 80, 0), Vector3.new(0, -600, 0), params)
	if resultado then
		return resultado.Position, resultado.Normal
	end
	return pontoAcima, Vector3.yAxis
end

-- 15.1 Rachaduras radiais que se abrem no solo
local function criarRachaduras(centro, quantidade)
	local rachaduras = {}
	for i = 1, quantidade do
		local ang = (i / quantidade) * math.pi * 2 + aleatorio(-0.1, 0.1)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local comprimento = aleatorio(45, 130)
		local largura = aleatorio(1.2, 3.6)

		local p = estado.trove:add(criarParte({
			Size = Vector3.new(largura, 0.6, 2),
			Color = CONFIG.COR_VAZIO,
			Material = Enum.Material.Neon,
			CFrame = CFrame.lookAt(centro + Vector3.new(0, 0.15, 0), centro + dir + Vector3.new(0, 0.15, 0)),
			Transparency = 0.05,
		}, estado.pasta))

		-- A rachadura "corre" pelo chão a partir do centro
		animar(p, aleatorio(0.35, 0.8), {
			Size = Vector3.new(largura, 0.6, comprimento),
			CFrame = p.CFrame * CFrame.new(0, 0, -comprimento * 0.5),
		}, Enum.EasingStyle.Quint, DIR_OUT)

		-- Brilho de energia dentro da fenda
		local brilho = estado.trove:add(criarParte({
			Size = Vector3.new(largura * 0.5, 0.4, 2),
			Color = CONFIG.COR_ENERGIA,
			Material = Enum.Material.Neon,
			CFrame = p.CFrame * CFrame.new(0, 0.12, 0),
			Transparency = 0.15,
		}, estado.pasta))
		animar(brilho, aleatorio(0.35, 0.8), {
			Size = Vector3.new(largura * 0.5, 0.4, comprimento * 0.92),
			CFrame = brilho.CFrame * CFrame.new(0, 0, -comprimento * 0.5),
		}, Enum.EasingStyle.Quint, DIR_OUT)
		animar(brilho, 3.5, { Transparency = 1 }, EASE_CINEMA, DIR_IN, 1.5)

		table.insert(rachaduras, { fenda = p, brilho = brilho, dir = dir, comprimento = comprimento })
	end
	return rachaduras
end

-- 15.2 Colunas de energia negra emergindo das fendas
local function criarColunas(centro, rachaduras)
	for i, r in ipairs(rachaduras) do
		if i % 2 == 0 then
			task.delay(aleatorio(0.15, 0.75), function()
				if estado.abortar or not estado.pasta then return end
				local pos = centro + r.dir * (r.comprimento * aleatorio(0.35, 0.9))
				local chao = encontrarChao(pos)
				local altura = aleatorio(70, 240)
				local largura = aleatorio(5, 14)
				local coluna = estado.trove:add(criarParte({
					Size = Vector3.new(largura, 2, largura),
					Color = CONFIG.COR_ENERGIA,
					Material = Enum.Material.Neon,
					Transparency = 0.25,
					CFrame = CFrame.new(chao + Vector3.new(0, 1, 0)),
				}, estado.pasta))
				animar(coluna, 0.35, {
					Size = Vector3.new(largura, altura, largura),
					CFrame = CFrame.new(chao + Vector3.new(0, altura * 0.5, 0)),
				}, Enum.EasingStyle.Exponential, DIR_OUT)
				animar(coluna, 1.6, { Transparency = 1 }, EASE_CINEMA, DIR_IN, 0.5)
			end)
		end
	end
end

-- 15.3 Detritos: pedras arremessadas com integração manual (sem física do motor).
-- Isso mantém tudo local, determinístico e livre de problemas de ownership de rede.
local function criarDetritos(centro, quantidade)
	local detritos = {}
	for _ = 1, quantidade do
		local tam = aleatorio(0.8, 4.5)
		local p = estado.trove:add(criarParte({
			Size = Vector3.new(tam, tam * aleatorio(0.6, 1.2), tam * aleatorio(0.6, 1.2)),
			Color = Color3.fromRGB(52, 48, 52),
			Material = Enum.Material.Slate,
			CFrame = CFrame.new(centro + Vector3.new(aleatorio(-6, 6), aleatorio(0, 4), aleatorio(-6, 6))),
		}, estado.pasta))
		local dir = Vector3.new(aleatorio(-1, 1), aleatorio(0.5, 1.6), aleatorio(-1, 1)).Unit
		table.insert(detritos, {
			parte = p,
			pos = p.Position,
			vel = dir * aleatorio(55, 165),
			giro = Vector3.new(aleatorio(-8, 8), aleatorio(-8, 8), aleatorio(-8, 8)),
			rot = CFrame.Angles(aleatorio(-3, 3), aleatorio(-3, 3), aleatorio(-3, 3)),
		})
	end

	local tempo = 0
	local cancelar
	cancelar = adicionarAtualizador(function(dt)
		tempo += dt
		for _, d in ipairs(detritos) do
			d.vel += Vector3.new(0, -110, 0) * dt        -- gravidade
			d.vel = d.vel * (1 - math.min(dt * 0.35, 1)) -- arrasto do ar
			d.pos += d.vel * dt
			d.rot = d.rot * CFrame.Angles(d.giro.X * dt, d.giro.Y * dt, d.giro.Z * dt)
			if d.parte.Parent then
				d.parte.CFrame = CFrame.new(d.pos) * d.rot
			end
		end
		if tempo > 4 then
			for _, d in ipairs(detritos) do
				if d.parte.Parent then animar(d.parte, 1.2, { Transparency = 1 }, EASE_CINEMA, DIR_IN) end
			end
			cancelar()
		end
	end)
	estado.trove:add(cancelar)
	return detritos
end

-- 15.4 Fragmentos do terreno que ficam SUSPENDIDOS no ar (gravidade quebrada)
local function criarFragmentosFlutuantes(centro, quantidade)
	local frags = {}
	for _ = 1, quantidade do
		local tam = aleatorio(0.7, 3.2)
		local alvo = centro + Vector3.new(aleatorio(-55, 55), aleatorio(6, 42), aleatorio(-55, 55))
		local p = estado.trove:add(criarParte({
			Size = Vector3.new(tam, tam * aleatorio(0.5, 1.3), tam),
			Color = Color3.fromRGB(44, 40, 46),
			Material = Enum.Material.Slate,
			Transparency = 1,
			CFrame = CFrame.new(centro) * CFrame.Angles(aleatorio(-3, 3), aleatorio(-3, 3), aleatorio(-3, 3)),
		}, estado.pasta))
		animar(p, 0.5, { Transparency = 0 }, EASE_CINEMA, DIR_OUT)
		table.insert(frags, { parte = p, alvo = alvo, fase = aleatorio(0, 6.28), t = 0 })
	end

	local cancelar
	local tempo = 0
	cancelar = adicionarAtualizador(function(dt)
		tempo += dt
		local t = os.clock()
		for _, f in ipairs(frags) do
			f.t = suavizar(f.t, 1, 1.2, dt)
			local flut = Vector3.new(0, math.sin(t * 0.9 + f.fase) * 1.2, 0)
			if f.parte.Parent then
				f.parte.CFrame = f.parte.CFrame:Lerp(
					CFrame.new(f.alvo + flut) * (f.parte.CFrame - f.parte.Position),
					1 - math.exp(-2.5 * dt))
			end
		end
		if tempo > 4.5 then
			-- e então a gravidade se lembra deles
			for _, f in ipairs(frags) do
				if f.parte.Parent then
					animar(f.parte, 1.2, {
						CFrame = f.parte.CFrame * CFrame.new(0, -aleatorio(20, 50), 0),
						Transparency = 1,
					}, Enum.EasingStyle.Quad, DIR_IN)
				end
			end
			cancelar()
		end
	end)
	estado.trove:add(cancelar)
	return frags
end

-- 15.5 Ondas de choque anelares
local function criarOndaDeChoque(centro, atraso, raioFinal, cor, espessura)
	task.delay(atraso, function()
		if estado.abortar or not estado.pasta then return end
		local anel = estado.trove:add(criarParte({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(espessura or 3, 6, 6),
			Color = cor or CONFIG.COR_ENERGIA_CLARA,
			Material = Enum.Material.Neon,
			Transparency = 0.25,
			-- Cylinder deitado: rotacionamos 90° em Z para o eixo X apontar para cima
			CFrame = CFrame.new(centro + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}, estado.pasta))
		animar(anel, 1.5, {
			Size = Vector3.new(espessura or 3, raioFinal, raioFinal),
			Transparency = 1,
		}, Enum.EasingStyle.Quint, DIR_OUT)
		task.delay(1.8, function() if anel.Parent then anel:Destroy() end end)
	end)
end

-- 15.6 A explosão completa
local function executarImpacto(pontoImpacto)
	local centro = encontrarChao(pontoImpacto)

	-- Clarão total
	local fx = estado.ref.fx
	if fx then
		fx.cor.Brightness = 1.0
		fx.bloom.Intensity = 8
		fx.blur.Size = 30
		animar(fx.cor,   1.4, { Brightness = -0.12, Contrast = 0.42 }, Enum.EasingStyle.Quart, DIR_OUT)
		animar(fx.bloom, 1.4, { Intensity = 1.6, Size = 40 },          Enum.EasingStyle.Quart, DIR_OUT)
		animar(fx.blur,  1.0, { Size = 6 },                            Enum.EasingStyle.Quart, DIR_OUT)
	end

	-- Núcleo da explosão: esfera brilhante que se expande e desaparece
	local nucleo = estado.trove:add(criarParte({
		Shape = Enum.PartType.Ball, Size = Vector3.one * 8,
		Color = Color3.fromRGB(220, 190, 255), Material = Enum.Material.Neon,
		CFrame = CFrame.new(centro + Vector3.new(0, 6, 0)),
	}, estado.pasta))
	animar(nucleo, 0.9, { Size = Vector3.one * 190, Transparency = 1 }, Enum.EasingStyle.Quint, DIR_OUT)

	local luzImpacto = estado.trove:add(criar("PointLight", {
		Brightness = 30, Range = 60, Color = CONFIG.COR_ENERGIA_CLARA, Shadows = true,
	}, nucleo))
	animar(luzImpacto, 1.6, { Brightness = 0 }, EASE_CINEMA, DIR_OUT)

	-- Cúpula de choque negra
	local cupula = estado.trove:add(criarParte({
		Shape = Enum.PartType.Ball, Size = Vector3.one * 12,
		Color = CONFIG.COR_VAZIO, Material = Enum.Material.Neon, Transparency = 0.3,
		CFrame = CFrame.new(centro),
	}, estado.pasta))
	animar(cupula, 1.3, { Size = Vector3.one * 300, Transparency = 1 }, Enum.EasingStyle.Quint, DIR_OUT)

	-- Poeira subindo
	local emissorPoeira = estado.trove:add(criarParte({
		Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(centro),
	}, estado.pasta))
	local poeira = criar("ParticleEmitter", {
		Texture = CONFIG.TEX_FUMACA,
		Color = ColorSequence.new(Color3.fromRGB(58, 54, 58), Color3.fromRGB(22, 20, 24)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 8),
			NumberSequenceKeypoint.new(1, 46),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.7, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(3.5, 7),
		Rate = 0, Speed = NumberRange.new(35, 95),
		SpreadAngle = Vector2.new(75, 75),
		Acceleration = Vector3.new(0, 4, 0),
		Drag = 2.2, LightEmission = 0.05, RotSpeed = NumberRange.new(-30, 30),
	}, emissorPoeira)
	poeira:Emit(180)
	task.delay(0.15, function() if poeira.Parent then poeira:Emit(90) end end)

	-- Faíscas de energia no impacto
	local faiscasImpacto = criar("ParticleEmitter", {
		Texture = CONFIG.TEX_BRILHO,
		Color = ColorSequence.new(CONFIG.COR_ENERGIA_CLARA, CONFIG.COR_ENERGIA),
		Size = NumberSequence.new(3.5, 0),
		Transparency = NumberSequence.new(0.1, 1),
		Lifetime = NumberRange.new(1.2, 2.6),
		Rate = 0, Speed = NumberRange.new(90, 260),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -60, 0),
		LightEmission = 1,
	}, emissorPoeira)
	faiscasImpacto:Emit(260)

	-- Geometria destrutiva
	local rachaduras = criarRachaduras(centro, 26)
	criarColunas(centro, rachaduras)
	criarDetritos(centro, 46)
	criarFragmentosFlutuantes(centro, 26)

	-- Ondas de choque em cascata
	criarOndaDeChoque(centro, 0.00, 460, CONFIG.COR_ENERGIA_CLARA, 4)
	criarOndaDeChoque(centro, 0.18, 620, CONFIG.COR_ENERGIA, 8)
	criarOndaDeChoque(centro, 0.45, 900, CONFIG.COR_VAZIO, 14)
	criarOndaDeChoque(centro, 0.85, 1300, CONFIG.COR_ENERGIA, 20)

	-- Raios que saltam do ponto de impacto de volta para o céu
	for _ = 1, 12 do
		task.spawn(function()
			task.wait(aleatorio(0, 0.4))
			if estado.abortar then return end
			desenharRaio(centro, centro + Vector3.new(aleatorio(-160, 160), aleatorio(180, 420), aleatorio(-160, 160)), {
				segmentos = 11, desvio = 34, espessura = aleatorio(3, 8),
				cor = CONFIG.COR_ENERGIA_CLARA, vida = aleatorio(0.3, 0.7), ramos = 3,
			})
		end)
	end

	-- Tremor devastador
	pancadaDeTremor(3.4, 0.75)

	-- Dissolve as rachaduras bem depois, para o jogador poder contemplar a cicatriz
	task.delay(6, function()
		for _, r in ipairs(rachaduras) do
			if r.fenda.Parent then animar(r.fenda, 2.5, { Transparency = 1 }, EASE_CINEMA, DIR_IN) end
		end
	end)

	return centro
end


--==============================================================================================
-- 16. AS FASES DA CINEMÁTICA
--==============================================================================================

--------------------------------------------------------------------------- FASE 1 — O ECLIPSE
local function fase1_Eclipse()
	local dur = CONFIG.T_ECLIPSE
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado

	-- A lua começa sua travessia
	animarEclipse(dur * 0.92)

	-- A luz do mundo morre lentamente
	animar(Lighting, dur, {
		Brightness      = 0.35,
		OutdoorAmbient  = Color3.fromRGB(18, 20, 30),
		Ambient         = Color3.fromRGB(8, 9, 16),
		ColorShift_Top  = Color3.fromRGB(24, 20, 40),
		ColorShift_Bottom = Color3.fromRGB(6, 6, 12),
		ExposureCompensation = -0.35,
		FogColor        = Color3.fromRGB(14, 14, 22),
		FogEnd          = 900,
		FogStart        = 40,
	}, EASE_CINEMA, DIR_INOUT)

	-- Temperatura de cor: o mundo esfria (dourado -> azul cadavérico)
	animar(fx.cor, dur, {
		Saturation = -0.55,
		Contrast   = 0.28,
		Brightness = -0.06,
		TintColor  = Color3.fromRGB(150, 172, 220),
	}, EASE_CINEMA, DIR_INOUT)
	animar(fx.bloom, dur, { Intensity = 1.5, Size = 34, Threshold = 0.85 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.raios, dur * 0.6, { Intensity = 0.24, Spread = 1 }, EASE_CINEMA, DIR_OUT)

	-- Atmosfera: densa, sem brilho, cheia de partículas em suspensão
	if estado.snapAtmos and estado.snapAtmos.inst then
		animar(estado.snapAtmos.inst, dur, {
			Density = 0.42, Offset = 0.28, Haze = 2.4, Glare = 0.6,
			Color = Color3.fromRGB(90, 95, 130), Decay = Color3.fromRGB(40, 42, 62),
		}, EASE_CINEMA, DIR_INOUT)
	end

	-- Nuvens volumétricas nativas ficam pesadas e negras
	if estado.snapClouds and estado.snapClouds.inst then
		estado.snapClouds.inst.Enabled = true
		animar(estado.snapClouds.inst, dur, {
			Cover = 0.94, Density = 0.14, Color = Color3.fromRGB(28, 26, 36),
		}, EASE_CINEMA, DIR_INOUT)
	end

	-- O vento cresce (afeta grama, folhagem e nuvens nativas do Roblox)
	local ventoBase = estado.snapVento
	local dirVento  = estado.skyRot.LookVector
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur and not estado.abortar do
			local a = (os.clock() - t0) / dur
			pcall(function()
				Workspace.GlobalWind = ventoBase:Lerp(dirVento * 62, a)
					+ Vector3.new(math.sin(os.clock() * 1.6) * 8 * a, 0, math.cos(os.clock() * 1.3) * 8 * a)
			end)
			RunService.RenderStepped:Wait()
		end
	end)

	-- Nuvens escuras giram ao redor do eclipse
	revelarNuvens(dur * 0.8, true)

	-- Cinzas caem, faíscas negras sobem, luz escura pulsante nos objetos próximos
	ajustarAmbiente(dur * 0.7, 26, 14, 0, 1.6)

	-- Sons ambientes desaparecem lentamente
	silenciarMundo(dur * 0.95)

	-- Câmera: o jogador mantém o controle, mas o mundo começa a tremer
	cam.tremor.alvo = 0.18
	cam.fov.alvo    = CONFIG.FOV_PADRAO + 8

	-- Luz dourada do eclipse aumentando enquanto o resto morre
	animar(estado.ref.eclipse.luz, dur, { Brightness = 2.2, Range = 60 }, EASE_CINEMA, DIR_INOUT)
	animar(estado.ref.eclipse.halo, dur, { Transparency = 0.86 }, EASE_CINEMA, DIR_INOUT)

	esperar(dur)

	-- TOTALIDADE: o sol some, resta apenas o anel de fogo
	animar(estado.ref.eclipse.sol, 1.2, { Color = CONFIG.COR_OURO_QUENTE }, EASE_CINEMA, DIR_INOUT)
end

--------------------------------------------------------------------------- FASE 2 — O SILÊNCIO
local function fase2_Silencio()
	local dur = CONFIG.T_SILENCIO
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado

	-- TUDO PARA. Nenhuma partícula. Nenhum vento. Nenhum som. Apenas o jogador.
	estado.p.congelado = true
	ajustarAmbiente(0.5, 0, 0, 0, 0.25)
	pcall(function() Workspace.GlobalWind = Vector3.zero end)
	pcall(function() SoundService.AmbientReverb = Enum.ReverbType.NoReverb end)

	-- A câmera assume o controle e se aproxima lentamente do personagem
	assumirCamera()
	cam.modo = "dirigida"
	cam.distancia.valor = 14; cam.distancia.alvo = 5.2; cam.distancia.velocidade = 0.55
	cam.altura.valor    = 3.4; cam.altura.alvo    = 2.6; cam.altura.velocidade    = 0.55
	cam.olharCeu.alvo   = 0
	cam.fov.alvo        = 44                 -- o mundo se fecha ao redor dele
	cam.fov.velocidade  = 0.7
	cam.tremor.alvo     = 0.0                -- silêncio absoluto, nem tremor existe
	cam.tremor.velocidade = 2.0

	-- Foco raso: só o personagem existe
	animar(fx.profundidade, dur, {
		FarIntensity = 0.65, NearIntensity = 0.15, FocusDistance = 6, InFocusRadius = 12,
	}, EASE_CINEMA, DIR_INOUT)
	animar(fx.blur, dur * 0.7, { Size = 3 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.cor, dur, { Saturation = -0.85, Contrast = 0.12, Brightness = -0.14 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.bloom, dur, { Intensity = 0.6 }, EASE_CINEMA, DIR_INOUT)

	esperar(dur)
end

--------------------------------------------------------------------------- FASE 3 — A ENTIDADE
local function fase3_Entidade()
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado
	local p   = estado.p

	-- O mundo volta a respirar — mas errado.
	p.congelado = false
	animar(fx.profundidade, 2.0, { FarIntensity = 0.1, NearIntensity = 0, InFocusRadius = 400 },
		EASE_CINEMA, DIR_INOUT)
	animar(fx.blur, 1.6, { Size = 0 }, EASE_CINEMA, DIR_INOUT)

	-- A câmera levanta o olhar. Devagar. Como quem não quer descobrir.
	cam.olharCeu.velocidade = 0.42
	cam.olharCeu.alvo = 1
	cam.distancia.alvo = 9
	cam.distancia.velocidade = 0.4
	cam.altura.alvo = 4.5
	cam.fov.alvo = 62
	cam.fov.velocidade = 0.45

	esperar(1.6)

	--------------------------------------------------------- DUAS LUZES NAS NUVENS
	-- Primeiro só o brilho difuso: pode ser qualquer coisa. Ainda dá para acreditar nisso.
	local ref = estado.ref.entidade
	local t0 = os.clock()
	local dur = 2.6
	local cancelar
	cancelar = adicionarAtualizador(function()
		local t = clamp((os.clock() - t0) / dur, 0, 1)
		p.brilhoOlho = t * 0.55
		if t >= 1 then cancelar() end
	end)
	estado.trove:add(cancelar)

	animar(fx.bloom, dur, { Intensity = 2.6, Size = 42, Threshold = 0.7 }, EASE_CINEMA, DIR_INOUT)
	esperar(dur)

	--------------------------------------------------------- AS LUZES VIRAM OLHOS
	-- As pálpebras se abrem. Não há mais dúvida sobre o que está ali.
	local t1 = os.clock()
	local durAbertura = 2.4
	local cancelar2
	cancelar2 = adicionarAtualizador(function()
		local t = clamp((os.clock() - t1) / durAbertura, 0, 1)
		local e = 1 - (1 - t) ^ 3 -- easing "out cubic": abre rápido e assenta
		p.aberturaOlho = e
		p.brilhoOlho   = 0.55 + e * 0.45
		if t >= 1 then cancelar2() end
	end)
	estado.trove:add(cancelar2)

	cam.tremor.alvo = 0.22
	esperar(1.2)

	--------------------------------------------------------- A SILHUETA
	-- Chifres, cabeça, ombros, garras e asas emergem das nuvens. Nunca por completo.
	revelarSilhueta(4.5, true)
	animar(fx.cor, 4.0, {
		Contrast = 0.45, Saturation = -0.62, Brightness = -0.1,
		TintColor = Color3.fromRGB(140, 152, 200),
	}, EASE_CINEMA, DIR_INOUT)

	cam.distancia.alvo = 13
	cam.altura.alvo = 6
	cam.fov.alvo = 72
	cam.orbita.alvo = 0.22
	cam.orbita.velocidade = 0.16

	esperar(CONFIG.T_ENTIDADE - 1.2 - dur - 1.6)
end

--------------------------------------------------------------------------- FASE 4 — PRESSÃO
local function fase4_Pressao()
	local dur = CONFIG.T_PRESSAO
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado

	-- Anéis colossais de energia acendem atrás da criatura
	revelarAneis(2.4, true)

	-- A gravidade falha: rochas se soltam do chão
	criarRochasFlutuantes(28)

	-- Árvores balançam violentamente
	balancarCenario()

	-- Vento caótico
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur + 8 and not estado.abortar do
			pcall(function()
				local t = os.clock()
				Workspace.GlobalWind = Vector3.new(
					math.noise(t * 0.7, 0) * 110,
					math.noise(t * 0.7, 1) * 40,
					math.noise(t * 0.7, 2) * 110)
			end)
			RunService.RenderStepped:Wait()
		end
	end)

	-- Raios negros nas nuvens
	iniciarTempestade(1.0)

	-- Partículas negras atravessando o céu + faíscas e cinzas de volta, mais intensas
	ajustarAmbiente(1.5, 42, 34, 26, 2.4)

	-- A iluminação pulsa lentamente, como um coração que não deveria existir
	local pulsando = true
	estado.trove:add(function() pulsando = false end)
	task.spawn(function()
		while pulsando and not estado.abortar do
			animar(Lighting, 1.6, { Brightness = 0.62, ExposureCompensation = -0.15 }, EASE_CINEMA, DIR_INOUT)
			task.wait(1.6)
			if not pulsando then break end
			animar(Lighting, 1.6, { Brightness = 0.18, ExposureCompensation = -0.5 }, EASE_CINEMA, DIR_INOUT)
			task.wait(1.6)
		end
	end)

	-- Pós-processamento: peso físico na tela
	animar(fx.blur,  dur * 0.5, { Size = 5 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.bloom, dur * 0.5, { Intensity = 3.2, Size = 48, Threshold = 0.62 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.cor,   dur * 0.5, { Contrast = 0.62, Saturation = -0.7, Brightness = -0.16 },
		EASE_CINEMA, DIR_INOUT)

	-- O chão treme e o FOV "respira" — sensação de pressão esmagadora
	cam.tremor.alvo = 0.62
	local respirando = true
	estado.trove:add(function() respirando = false end)
	task.spawn(function()
		while respirando and not estado.abortar do
			cam.fov.alvo = 82; cam.fov.velocidade = 0.5
			task.wait(2.0)
			if not respirando then break end
			cam.fov.alvo = 66
			task.wait(2.0)
		end
	end)

	esperar(dur)

	-- Encerra os laços desta fase para que a Fase 5 tenha controle exclusivo da luz e do FOV
	pulsando  = false
	respirando = false
end

--------------------------------------------------------------------------- FASE 5 — O ATAQUE
local function fase5_Ataque()
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado
	local p   = estado.p

	--------------------------------------------------------- ERGUER A MÃO
	-- Lento. Deliberado. Ela não tem pressa: você não vai a lugar nenhum.
	local t0 = os.clock()
	local durMao = 2.6
	local cancelar
	cancelar = adicionarAtualizador(function()
		local t = clamp((os.clock() - t0) / durMao, 0, 1)
		p.levantarMao = t * t * (3 - 2 * t)
		if t >= 1 then cancelar() end
	end)
	estado.trove:add(cancelar)

	cam.orbita.alvo = -0.35
	cam.distancia.alvo = 18
	cam.fov.alvo = 76
	esperar(durMao)

	--------------------------------------------------------- A ESFERA CRESCE
	local durCarga = CONFIG.T_CARGA
	carregarEsfera(durCarga, 900)

	-- Tudo é sugado em direção à esfera: o próprio ar reconhece o que vem aí
	animar(fx.cor,   durCarga, { Brightness = -0.3, Contrast = 0.8 }, Enum.EasingStyle.Exponential, DIR_IN)
	animar(fx.bloom, durCarga, { Intensity = 5.0, Threshold = 0.45 }, Enum.EasingStyle.Exponential, DIR_IN)
	cam.tremor.alvo = 1.5
	cam.tremor.velocidade = 0.6
	cam.fov.alvo = 92
	cam.fov.velocidade = 0.35

	-- Raios convergindo para a esfera
	task.spawn(function()
		local fim = os.clock() + durCarga
		while os.clock() < fim and not estado.abortar do
			task.wait(aleatorio(0.1, 0.4))
			local centro = cframeMundoDoGrupo("maoAtaque", CFrame.new(0, 520, 320)).Position
			local origem = centro + vetorAleatorio() * aleatorio(600, 1400)
			desenharRaio(origem, centro, {
				segmentos = 9, desvio = 90, espessura = aleatorio(4, 12),
				cor = CONFIG.COR_ENERGIA_CLARA, vida = aleatorio(0.2, 0.45), ramos = 2,
			})
		end
	end)

	esperar(durCarga)

	--------------------------------------------------------- O PUNHO SE FECHA
	local t1 = os.clock()
	local cancelar2
	cancelar2 = adicionarAtualizador(function()
		local t = clamp((os.clock() - t1) / 0.35, 0, 1)
		p.fecharMao = t
		-- as falanges se dobram: encolhemos o grupo da mão para "fechar" o punho
		if t >= 1 then cancelar2() end
	end)
	estado.trove:add(cancelar2)

	-- Um último instante de silêncio antes do fim do mundo
	cam.tremor.alvo = 0
	cam.tremor.velocidade = 8
	animar(fx.blur, 0.25, { Size = 0 }, EASE_SUAVE, DIR_OUT)
	esperar(0.55)

	--------------------------------------------------------- O DISPARO
	-- Alvo: um pouco à frente do jogador. Ela não erra — ela escolhe.
	local alvo = posicaoJogador() + estado.skyRot.LookVector * -26
	local chao = encontrarChao(alvo)

	-- A câmera recua para caber o feixe inteiro no quadro
	cam.distancia.alvo = 42
	cam.distancia.velocidade = 3.5
	cam.altura.alvo = 14
	cam.olharCeu.alvo = 0.55
	cam.olharCeu.velocidade = 3.0
	cam.fov.alvo = 100
	cam.fov.velocidade = 6

	dispararFeixe(chao)
	pancadaDeTremor(1.8, 1.2)

	-- O feixe leva um instante para percorrer o céu inteiro
	esperar(0.45)

	--------------------------------------------------------- IMPACTO
	executarImpacto(chao)

	-- Câmera baixa e se aproxima da cratera
	cam.olharCeu.alvo = 0.12
	cam.olharCeu.velocidade = 1.4
	cam.distancia.alvo = 34
	cam.distancia.velocidade = 1.0
	cam.altura.alvo = 10
	cam.fov.alvo = 84
	cam.fov.velocidade = 1.2

	esperar(1.4)
	dissolverFeixe(1.6)
	esperar(CONFIG.T_IMPACTO - 1.4)
end

--------------------------------------------------------------------------- FASE 6 — ENCERRAMENTO
local function fase6_Encerramento()
	local dur = CONFIG.T_ENCERRAMENTO
	local fx  = estado.ref.fx
	local cam = estado.cameraEstado
	local p   = estado.p

	-- Ela continua olhando. Ainda. Sem pressa nenhuma.
	cam.olharCeu.alvo = 1
	cam.olharCeu.velocidade = 0.7
	cam.distancia.alvo = 16
	cam.altura.alvo = 6
	cam.fov.alvo = 70
	cam.tremor.alvo = 0.12
	esperar(2.2)

	--------------------------------------------------------- OS OLHOS SE FECHAM
	-- A primeira e única vez que eles se movem assim.
	local t0 = os.clock()
	local durFechar = 2.2
	local cancelar
	cancelar = adicionarAtualizador(function()
		local t = clamp((os.clock() - t0) / durFechar, 0, 1)
		p.aberturaOlho = (1 - t) ^ 1.4
		p.brilhoOlho   = (1 - t) ^ 2.2
		if t >= 1 then cancelar() end
	end)
	estado.trove:add(cancelar)
	esperar(durFechar)

	--------------------------------------------------------- ELA RECUA
	local t1 = os.clock()
	local durRecuo = 3.0
	local cancelar2
	cancelar2 = adicionarAtualizador(function()
		local t = clamp((os.clock() - t1) / durRecuo, 0, 1)
		p.recuo = t * t * (3 - 2 * t)
		if t >= 1 then cancelar2() end
	end)
	estado.trove:add(cancelar2)

	revelarSilhueta(durRecuo * 0.9, false)
	revelarAneis(1.8, false)

	-- As nuvens se fecham sobre o lugar onde ela estava
	local n = estado.ref.nuvens
	if n then
		for _, item in ipairs(n.veu) do
			animar(item.parte, 2.2, { Transparency = 0 }, EASE_CINEMA, DIR_INOUT)
		end
	end

	esperar(2.4)

	--------------------------------------------------------- O ECLIPSE TERMINA
	-- A lua segue seu caminho e o sol volta a queimar.
	local ecl = estado.ref.eclipse
	local partida = estado.grupos["lua"].transform
	local t2 = os.clock()
	local durSaida = dur * 0.55
	local cancelar3
	cancelar3 = adicionarAtualizador(function()
		local t = clamp((os.clock() - t2) / durSaida, 0, 1)
		local e = t * t * (3 - 2 * t)
		estado.grupos["lua"].transform = partida:Lerp(
			CFrame.new(CONFIG.RAIO_CORONA * 3.6, -CONFIG.RAIO_CORONA * 1.2, -10), e)
		if t >= 1 then cancelar3() end
	end)
	estado.trove:add(cancelar3)

	animar(ecl.sol, durSaida, { Color = Color3.fromRGB(255, 244, 214) }, EASE_CINEMA, DIR_INOUT)

	-- A luz do sol retorna
	local snap = estado.snapLighting
	animar(Lighting, durSaida, {
		Brightness       = snap.Brightness or 2,
		OutdoorAmbient   = snap.OutdoorAmbient or Color3.fromRGB(128, 128, 128),
		Ambient          = snap.Ambient or Color3.fromRGB(0, 0, 0),
		ColorShift_Top   = snap.ColorShift_Top or Color3.new(),
		ColorShift_Bottom= snap.ColorShift_Bottom or Color3.new(),
		ExposureCompensation = snap.ExposureCompensation or 0,
		FogColor         = snap.FogColor or Color3.fromRGB(192, 192, 192),
		FogEnd           = snap.FogEnd or 100000,
		FogStart         = snap.FogStart or 0,
	}, EASE_CINEMA, DIR_INOUT)

	-- O vento diminui
	task.spawn(function()
		local base = Workspace.GlobalWind
		local t3 = os.clock()
		while os.clock() - t3 < durSaida and not estado.abortar do
			local a = (os.clock() - t3) / durSaida
			pcall(function() Workspace.GlobalWind = base:Lerp(estado.snapVento, a) end)
			RunService.RenderStepped:Wait()
		end
	end)

	-- Os efeitos visuais se dissolvem suavemente
	revelarNuvens(durSaida * 0.8, false)
	ajustarAmbiente(durSaida * 0.7, 0, 0, 0, 0)
	animar(fx.cor,   durSaida, { Saturation = 0, Contrast = 0, Brightness = 0,
		TintColor = Color3.fromRGB(255, 255, 255) }, EASE_CINEMA, DIR_INOUT)
	animar(fx.bloom, durSaida, { Intensity = 0.2, Size = 24, Threshold = 1.4 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.blur,  durSaida * 0.6, { Size = 0 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.raios, durSaida, { Intensity = snap.Brightness and 0.05 or 0.05 }, EASE_CINEMA, DIR_INOUT)
	animar(fx.profundidade, durSaida, { FarIntensity = 0, NearIntensity = 0 }, EASE_CINEMA, DIR_INOUT)

	if estado.snapAtmos and estado.snapAtmos.inst and not estado.snapAtmos.criada then
		animar(estado.snapAtmos.inst, durSaida, {
			Density = estado.snapAtmos.Density, Offset = estado.snapAtmos.Offset,
			Haze = estado.snapAtmos.Haze, Glare = estado.snapAtmos.Glare,
			Color = estado.snapAtmos.Color, Decay = estado.snapAtmos.Decay,
		}, EASE_CINEMA, DIR_INOUT)
	end
	if estado.snapClouds and estado.snapClouds.inst and not estado.snapClouds.criada then
		animar(estado.snapClouds.inst, durSaida, {
			Cover = estado.snapClouds.Cover, Density = estado.snapClouds.Density,
			Color = estado.snapClouds.Color,
		}, EASE_CINEMA, DIR_INOUT)
	end

	devolverSons(durSaida)

	-- A câmera volta para o jogador
	cam.olharCeu.alvo = 0
	cam.olharCeu.velocidade = 0.55
	cam.distancia.alvo = 12
	cam.altura.alvo = 3
	cam.fov.alvo = CONFIG.FOV_PADRAO
	cam.tremor.alvo = 0

	esperar(durSaida * 0.75)

	------------------------------------------------------------------------------------------
	-- O ÚLTIMO DETALHE
	-- Por menos de um segundo, os olhos voltam. Só para você nunca ter certeza.
	------------------------------------------------------------------------------------------
	cam.olharCeu.alvo = 0.8
	cam.olharCeu.velocidade = 4.0
	p.recuo = 0.35

	local t4 = os.clock()
	local durSusto = 0.85
	local cancelar4
	cancelar4 = adicionarAtualizador(function()
		local t = clamp((os.clock() - t4) / durSusto, 0, 1)
		-- Sobe rápido, some rápido: uma curva em sino.
		local intensidade = math.sin(t * math.pi) ^ 0.6
		p.aberturaOlho = intensidade
		p.brilhoOlho   = intensidade * 0.9
		if t >= 1 then
			p.aberturaOlho = 0
			p.brilhoOlho = 0
			cancelar4()
		end
	end)
	estado.trove:add(cancelar4)

	-- Um sussurro visual: bloom rápido, tremor mínimo, quase imperceptível
	animar(fx.bloom, 0.25, { Intensity = 2.2 }, EASE_SUAVE, DIR_OUT)
	task.delay(0.5, function()
		if fx.bloom.Parent then animar(fx.bloom, 0.6, { Intensity = 0.2 }, EASE_SUAVE, DIR_IN) end
	end)
	pancadaDeTremor(0.25, 3.0)

	esperar(durSusto + 0.4)

	-- ... e agora sim. Talvez.
	cam.olharCeu.alvo = 0
	cam.olharCeu.velocidade = 1.6
	esperar(1.0)
end


--==============================================================================================
-- 17. ORQUESTRAÇÃO / LIMPEZA
--==============================================================================================

local function limparTudo()
	-- Restaura o mundo ANTES de destruir os efeitos, para não haver um frame inconsistente
	restaurarAmbiente()
	devolverCamera()

	-- Devolve os sons imediatamente caso a cinemática tenha sido abortada
	for _, dados in ipairs(estado.snapSons) do
		if dados.som and dados.som.Parent then
			pcall(function() dados.som.Volume = dados.volume end)
		end
	end

	if estado.trove then
		estado.trove:limpar()
		estado.trove = nil
	end

	table.clear(estado.atualizadores)
	table.clear(estado.partesCeu)
	table.clear(estado.itemPorParte)
	table.clear(estado.grupos)
	table.clear(estado.ref)
	estado.cameraEstado = nil

	if estado.pasta then
		estado.pasta:Destroy()
		estado.pasta = nil
	end

	estado.p.congelado    = false
	estado.p.aberturaOlho = 0
	estado.p.brilhoOlho   = 0
	estado.p.levantarMao  = 0
	estado.p.fecharMao    = 0
	estado.p.recuo        = 0
	estado.p.olhar        = Vector2.new(0, 0)
	estado.ativo          = false
end

-- Executa a habilidade inteira
local function invocarEclipse()
	if estado.ativo or estado.emCooldown then return end
	local char, raiz = obterPersonagem()
	if not char or not raiz then return end

	estado.ativo   = true
	estado.abortar = false
	camera = Workspace.CurrentCamera

	-- Infraestrutura --------------------------------------------------------------------
	estado.trove = Trove.novo()
	troveAtivo   = estado.trove

	-- Pasta raiz: filha da Camera => 100% local, nunca replicada, nunca colide com nada.
	estado.pasta = estado.trove:add(criar("Folder", { Name = "EclipseDoDeusEsquecido_FX" }, camera))

	fotografarAmbiente()
	fotografarSons()
	prepararCeu()
	criarCamera()
	criarPosProcessamento()

	-- Construção do espetáculo ------------------------------------------------------------
	definirGrupo("raiz", CFrame.identity)
	construirEclipse()
	construirNuvens()
	construirEntidade()
	construirAmbiente()
	construirEsferaDeEnergia()

	-- Loop mestre: um único bind de render alimenta câmera, céu e todos os atualizadores.
	-- Prioridade acima da câmera padrão para que nosso CFrame seja sempre a palavra final.
	local NOME_BIND = "EclipseDoDeusEsquecido_Render"
	RunService:BindToRenderStep(NOME_BIND, Enum.RenderPriority.Camera.Value + 10, function(dt)
		-- dt é fornecido pelo motor: todas as animações contínuas são independentes de FPS
		local ok, erro = pcall(function()
			atualizarCamera(dt)
			-- copiamos a lista porque um atualizador pode se remover durante a iteração
			local lista = table.clone(estado.atualizadores)
			for _, fn in ipairs(lista) do
				fn(dt)
			end
			atualizarCeu()
		end)
		if not ok then
			warn("[Eclipse do Deus Esquecido] erro no loop de render: " .. tostring(erro))
		end
	end)
	estado.trove:add(function() RunService:UnbindFromRenderStep(NOME_BIND) end)

	-- Sequência das fases ------------------------------------------------------------------
	local ok, erro = pcall(function()
		fase1_Eclipse()
		fase2_Silencio()
		fase3_Entidade()
		fase4_Pressao()
		fase5_Ataque()
		fase6_Encerramento()
	end)

	if not ok and tostring(erro) ~= "ECLIPSE_ABORTADO" then
		warn("[Eclipse do Deus Esquecido] " .. tostring(erro))
	end

	limparTudo()
	troveAtivo = nil

	-- Cooldown
	estado.emCooldown = true
	task.delay(CONFIG.COOLDOWN, function() estado.emCooldown = false end)
end

-- Interrompe a cinemática (morte, saída do jogo, troca de personagem)
local function abortar()
	if not estado.ativo then return end
	estado.abortar = true
end


--==============================================================================================
-- 18. INTERFACE E ENTRADA
--==============================================================================================

local function construirInterface()
	local playerGui = player:WaitForChild("PlayerGui")

	local tela = estado.troveFixo:add(criar("ScreenGui", {
		Name = "EclipseDoDeusEsquecido_UI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
	}, playerGui))

	-- Container posicionado acima do botão de pulo padrão do mobile
	local botao = criar("TextButton", {
		Name = "BotaoEclipse",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -28, 1, -180),
		Size = UDim2.fromOffset(88, 88),
		BackgroundColor3 = Color3.fromRGB(10, 9, 14),
		BackgroundTransparency = 0.15,
		AutoButtonColor = false,
		Text = "",
		Visible = UserInputService.TouchEnabled, -- só aparece em dispositivos com toque
	}, tela)

	criar("UICorner", { CornerRadius = UDim.new(1, 0) }, botao)
	criar("UIStroke", {
		Color = CONFIG.COR_OURO, Thickness = 2, Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, botao)

	-- Disco interior imitando o eclipse
	local anel = criar("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(52, 52),
		BackgroundColor3 = CONFIG.COR_OURO,
		BackgroundTransparency = 0.1,
	}, botao)
	criar("UICorner", { CornerRadius = UDim.new(1, 0) }, anel)

	local lua = criar("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Color3.fromRGB(6, 5, 10),
	}, anel)
	criar("UICorner", { CornerRadius = UDim.new(1, 0) }, lua)

	local rotulo = criar("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.fromOffset(120, 18),
		BackgroundTransparency = 1,
		Text = "ECLIPSE",
		TextColor3 = CONFIG.COR_OURO,
		TextSize = 12,
		Font = Enum.Font.GothamBold,
		TextTransparency = 0.25,
	}, botao)

	-- Feedback visual de toque
	estado.troveFixo:add(botao.MouseButton1Down:Connect(function()
		animar(botao, 0.12, { Size = UDim2.fromOffset(78, 78) }, EASE_SUAVE, DIR_OUT)
	end))
	estado.troveFixo:add(botao.MouseButton1Up:Connect(function()
		animar(botao, 0.22, { Size = UDim2.fromOffset(88, 88) }, EASE_IMPACTO, DIR_OUT)
	end))
	estado.troveFixo:add(botao.Activated:Connect(function()
		invocarEclipse()
	end))

	-- Estado do botão durante execução/recarga
	estado.troveFixo:add(RunService.Heartbeat:Connect(function()
		local disponivel = (not estado.ativo) and (not estado.emCooldown)
		botao.BackgroundTransparency = disponivel and 0.15 or 0.6
		rotulo.TextTransparency = disponivel and 0.25 or 0.7
		anel.BackgroundTransparency = disponivel and 0.1 or 0.55
	end))

	estado.ref.ui = { tela = tela, botao = botao }
	return tela
end

local function conectarEntrada()
	estado.troveFixo:add(UserInputService.InputBegan:Connect(function(input, digitando)
		if digitando then return end -- respeita a caixa de chat
		if input.KeyCode == CONFIG.TECLA_PC or input.KeyCode == CONFIG.BOTAO_GAMEPAD then
			invocarEclipse()
		end
	end))

	-- Interrupções seguras
	estado.troveFixo:add(Players.PlayerRemoving:Connect(function(p)
		if p == player then abortar() end
	end))

	estado.troveFixo:add(player.CharacterRemoving:Connect(function()
		abortar()
	end))

	-- Se a câmera for recriada (respawn), abortamos para não deixar efeitos órfãos
	estado.troveFixo:add(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if estado.ativo then abortar() end
		camera = Workspace.CurrentCamera
	end))
end


--==============================================================================================
-- INICIALIZAÇÃO
--==============================================================================================

-- Garante que o personagem exista antes de montar a interface
if not player.Character then
	player.CharacterAdded:Wait()
end

construirInterface()
conectarEntrada()

-- Limpeza total caso o próprio LocalScript seja destruído (troca de mapa, teleporte, etc.)
script.Destroying:Connect(function()
	abortar()
	task.defer(function()
		limparTudo()
		estado.troveFixo:limpar()
	end)
end)

print("[Eclipse do Deus Esquecido] pronto. Pressione "
	.. CONFIG.TECLA_PC.Name .. " (PC) ou toque no botão (mobile) para invocar.")

--==================================================================================================
-- FIM DO SCRIPT
--
-- "Ela não atacou porque você a desafiou.
--  Ela atacou porque, por um instante, você achou que ela tinha ido embora."
--==================================================================================================
