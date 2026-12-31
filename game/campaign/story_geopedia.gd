extends Control
## Read-only shared Geopédia. The teaching geoid is fictional and not a solver input.

const Frame = preload("res://science/map_frame.gd")
const Rain = preload("res://science/drainage_rain_onset.gd")
const Inventory = preload("res://science/drainage_ray_inventory.gd")
const COVERAGE_TOPIC := 3
const OVERLAP_TOPIC := 4
const RIG_OVERLAP_REFERENCE = preload("res://campaign/original_camera_rig_overlap_summary.json")
const RIG_OVERLAP_TOGGLE := [["Read original rig overlap examples", "Return to frame overlap"], ["Ler exemplos originais de sobreposição", "Voltar à sobreposição"]]
const RIG_OVERLAP_NOTE := ["Prepared diagnostic only. Missing is not measured zero; the original summary is not mission acceptance.", "Somente diagnóstico preparado. Ausente não é zero medido; o resumo original não aprova missão."]
const ENTRY_RIG_REFERENCE = preload("res://campaign/original_entry_platform_camera_rigs.json")
const ENTRY_RIG_TOGGLE := [["Read original entry camera rigs", "Return to frame overlap"], ["Ler configurações originais das câmeras", "Voltar à sobreposição"]]
const ENTRY_RIG_NOTE := ["Reference only. It does not install equipment, capture photos, consume storage or approve a survey.", "Somente consulta. Não instala equipamento, captura fotos, consome armazenamento nem aprova levantamento."]
const LIDAR_ARTICLE = preload("res://campaign/geopedia_lidar_occlusion.json")
const LIDAR_BUTTON := [
	["Read original LiDAR occlusion article", "Return to field coverage"],
	["Ler artigo original sobre oclusão LiDAR", "Voltar à cobertura de campo"],
]
const LIDAR_NOTE := [
	"Archive only. It does not record another pass or approve a survey.",
	"Apenas consulta. Não registra outra passada nem aprova um levantamento.",
]
const LIDAR_MATERIAL_REFERENCE = preload("res://campaign/original_lidar_material_response.json")
const LIDAR_MATERIAL_TOGGLE := [["Read original material response", "Return to LiDAR multiple returns"], ["Ler resposta original dos materiais", "Voltar aos múltiplos retornos"]]
const LIDAR_MATERIAL_NOTE := ["Original simulation probabilities, not field measurements or a mission gate.", "Probabilidades da simulação original, não medições de campo nem aprovação de missão."]
const LIDAR_RETURNS = preload("res://campaign/geopedia_lidar_returns.json")
const RETURNS_BUTTON := [
	["Read original LiDAR multiple-returns article", "Return to field coverage"],
	["Ler artigo original sobre múltiplos retornos LiDAR", "Voltar à cobertura de campo"],
]
const RETURNS_NOTE := [
	"Teaching example: returns at 4 m, 7 m and 11 m. The two vegetation surfaces leave 0.40 then 0.16 of the initial energy. No scan is recorded.",
	"Exemplo didático: retornos a 4 m, 7 m e 11 m. As duas superfícies de vegetação deixam 0,40 e depois 0,16 da energia inicial. Nenhuma varredura é registrada.",
]
const PARALLAX_TOPIC := 6
const Sidewalk = preload("res://science/sidewalk_relative_checks.gd")
const SIDEWALK_TOPIC := 7
const RMSE_ARCHIVE = preload("res://campaign/geopedia_rmse.json")
const RMSE_TOGGLE := [
	["Read RMSE and independent checks", "Back to width and curb-height practice"],
	["Ler sobre RMSE e checagem independente", "Voltar à prática de largura e altura da guia"],
]
const RMSE_NOTE := [
	"Original reference. No survey result or approval is calculated here.",
	"Referência original. Não calcula resultado nem aprova levantamento.",
]
const TIMING_TOPIC := 8
const RACK_TOPIC := 9
const FACTIONS_TOPIC := 10
const CALM_POLICY = preload("res://science/original_calm_policy.gd")
const CALM_TOGGLE := [["Read original Calm City protection", "Return to faction overview"], ["Ler proteção original da Cidade calma", "Voltar às facções"]]
const CALM_NOTE := ["Prepared reference only. No live protection, survey permission or approval changes.", "Apenas consulta. Não altera proteção ativa, autorização nem aprovação de levantamento."]
const FACTION_IDENTITY = preload("res://campaign/original_faction_visual_identity.json")
const FACTION_NAMES = preload("res://campaign/sao_datum_faction_catalog.json")
const FACTION_TOGGLE := [["View original palettes", "Back to faction overview"], ["Ver paletas originais", "Voltar às facções"]]
const FACTION_NEXT := ["Next faction", "Próxima facção"]
const FACTION_NOTE := ["Original identifiers and colors only. No encounter, territory access, permission or reward.", "Somente identificadores e cores originais. Não inicia encontro, acesso a território, autorização ou recompensa."]
const PORT_FOREMAN = preload("res://campaign/port_foreman_cue.json")
const PORT_FOREMAN_NOTE := [
	"Original dock dialogue · Mestre Bastos\n%s\nReading does not change your mode or start an encounter.",
	"Diálogo original no cais · Mestre Bastos\n%s\nA leitura não muda o modo nem inicia um encontro.",
]
const BENCH_ARTICLE = preload("res://campaign/geopedia_camera_calibration.json")
const BENCH_TOGGLE := [
	["Read original camera calibration article", "Return to camera mount history"],
	["Ler artigo original de calibração de câmera", "Voltar ao histórico da montagem"],
]
const BENCH_NOTE := [
	"Held-out example: 1.20 px per axis gives 1.697 px in 2D, above 1.50 px. Reading does not calibrate the camera.",
	"Exemplo em pose reservada: 1,20 px por eixo dá 1,697 px em 2D, acima de 1,50 px. A leitura não calibra a câmera.",
]
const DMI_ARTICLE = preload("res://campaign/geopedia_dmi_zupt.json")
const DMI_NUMERIC = preload("res://science/original_dmi_zupt.gd")
const DMI_CASES = preload("res://science/original_wheel_dmi.json")
const ZUPT_CASES = preload("res://science/original_zupt_sequence.json")
const DMI_NUMERIC_BUTTON := [
	["Read original wheel-speed examples","Read original ZUPT evidence examples","Return to DMI and zero-velocity article"],
	["Ver exemplos de velocidade da roda","Ver exemplos de evidência ZUPT","Voltar ao artigo sobre DMI e velocidade zero"]]
const DMI_NUMERIC_NOTE := [
	"Reference only. A matching wheel/IMU pattern is not proof of absolute position or real stationarity.",
	"Apenas referência. Um padrão roda/IMU não comprova posição absoluta nem parada real."]

const IMU_ARTICLE = preload("res://campaign/geopedia_imu_ins.json")
const IMU_TOGGLE := [
	["Read IMU and inertial navigation", "Back to DMI and zero-velocity"],
	["Ler sobre IMU e navegação inercial", "Voltar a DMI e velocidade zero"],
]
const IMU_NOTE := [
	"Original reference only. Reading does not apply calibration or change the survey.",
	"Apenas referência original. A leitura não aplica calibração nem altera o levantamento.",
]
const DMI_TOGGLE := [
	["Read DMI and zero-velocity article", "Show camera mount history"],
	["Ler artigo sobre DMI e velocidade zero", "Mostrar histórico da montagem"],
]
const DMI_NOTE := [
	"Velocity is not position. This reading does not record a portal stop or approve a survey.",
	"Velocidade não é posição. A consulta não registra uma parada no túnel nem aprova um levantamento.",
]
const RACK_REFERENCE = preload("res://campaign/mount_revision_reference.json")
const RACK_NOTE := [
	"Prepared numbers only. No live calibration or survey check.",
	"Valores didáticos. Não calibra sensores nem valida levantamentos.",
]
const DRIFT_REFERENCE = preload("res://campaign/geopedia_trajectory_drift.json")
const DRIFT_BUTTON := [
	["Read trajectory drift article", "Return to time synchronization"],
	["Ler artigo sobre deriva da trajetória", "Voltar à sincronização temporal"],
]
const DRIFT_NOTE := [
	"This is a reference. It does not change a GNSS fix or approve a survey.",
	"Somente consulta. Não altera uma solução GNSS nem aprova o levantamento.",
]
const ORIGINAL_NAV_MAP = preload("res://campaign/original_navigation_overlay.json")
const ORIGINAL_NAV_START = preload("res://campaign/original_navigation_initialization.json")
const NAV_START_BUTTON := [
	["Read how the estimate starts", "Return to the original map"],
	["Ler sobre o início da estimativa", "Voltar ao mapa original"],
]
const NAV_START_TITLE := ["Navigation: starting the original city estimate", "Navegação: início da estimativa original"]
const NAV_START_EXAMPLE := [
	"A current GNSS position and observed heading must share an epoch. In the prepared example, positions %s s apart give initial East/North/Up velocity [%d, %d, %d] m/s.",
	"Posição GNSS disponível e rumo observado devem ter a mesma época. No exemplo, posições separadas por %s s dão velocidade inicial [%d, %d, %d] m/s em Leste/Norte/vertical.",
]
const NAV_START_LIMIT := [
	"One fix alone cannot give velocity. A prior fix %s s old is too old here. With two fresh positions but no heading, the estimate still waits for heading.",
	"Uma posição só não dá velocidade. Uma posição de %s s atrás é antiga demais. Com duas posições recentes mas sem rumo, a estimativa ainda espera o rumo.",
]
const NAV_START_NOTE := [
	"Read-only example. It does not start sensors, obtain an RTK fix, or change the shared timer.",
	"Exemplo de consulta. Não inicia sensores, não obtém RTK fixo nem altera o temporizador compartilhado.",
]
const NAV_MAP_BUTTON := [
	["Read original navigation map", "Return to trajectory drift"],
	["Ler sobre o mapa original", "Voltar à deriva da trajetória"],
]
const NAV_MAP_TITLE := ["Navigation: reading the original city map", "Navegação: leitura do mapa original da cidade"]
const NAV_MAP_EXAMPLE := [
	"The triangle is the vehicle; the diamond is the estimate. At %d Hz, an initialized %d s example retains %d positions from %s to %s s.",
	"O triângulo é o veículo; o losango é a estimativa. A %d Hz, o exemplo de %d s já inicializado conserva %d posições de %s a %s s.",
]
const NAV_MAP_LIMIT := [
	"Hiding the trail does not stop the sensors. Reloading clears the temporary trail, not saved observations.",
	"Ocultar o traçado não desliga os sensores. Recarregar limpa o traçado temporário, não as observações salvas.",
]
const NAV_MAP_NOTE := [
	"The East/North ±1σ axes are marginal model uncertainty, not a confidence ellipse or measured error.",
	"Os eixos Leste/Norte de ±1σ são incertezas marginais do modelo, não uma elipse de confiança nem erro medido.",
]
const TIMING_REFERENCE = preload("res://campaign/geopedia_time_sync.json")
const TIMING_BUTTON := [
	["Read original article", "Show two-speed example"],
	["Ler verbete original", "Mostrar exemplo com duas velocidades"],
]
const GNSS_BASE = preload("res://campaign/geopedia_base_rtk_ppk.json")
const DIFFERENTIAL = preload("res://science/original_differential_reference.gd")
const DGNSS_RENTAL = preload("res://science/original_dgnss_base_rental.json")
const DGNSS_ROVER = preload("res://science/original_dgnss_rover_gates.json")
const PPK_PREFLIGHT = preload("res://science/original_ppk_preflight.json")
const PPK_CONTROL = preload("res://science/original_ppk_control_gate.json")
const DIFFERENTIAL_BUTTON := [
	["Worked DGNSS / PPK examples", "Next: rover range", "Next: PPK log and sigma", "Next: independent controls", "Return to original base lesson"],
	["Exemplos DGNSS / PPK", "Próximo: alcance do rover", "Próximo: log e sigma PPK", "Próximo: controles independentes", "Voltar à explicação original da base"],
]
const DIFFERENTIAL_NOTE := [
	"Prepared original model examples only. No base is rented, observation corrected, trajectory smoothed or mission completed.",
	"Exemplos preparados do modelo original. Não aluga base, corrige observação, suaviza trajetória nem conclui missão.",
]
const GNSS_BASE_BUTTON := [
	["Read original GNSS base lesson", "Return to Geodesy FM"],
	["Ler explicação original sobre a base GNSS", "Voltar à Geodésia FM"],
]
const HELENA_TOPIC := 11
const HELENA_ARCHIVE = preload("res://campaign/geodesy_fm_original.json")
const HELENA_BUTTON := [
	["Read original broadcast", "Show field notes"],
	["Ler programa original", "Mostrar notas de campo"],
]
const HELENA_NOTE := [
	"Archive only. A red light alone does not prove a stop; the lever-arm line is not an error formula.",
	"Apenas arquivo. O sinal vermelho não comprova uma parada; a fala sobre braço de alavanca não é uma fórmula de erro.",
]
const ORLA_TOPIC := 14
const MARKS_TOPIC := 15
const NEWS_TOPIC := 16
const CITY_DETOUR_TOPIC := 17
const FLEET_TOPIC := 18
const KOMBI_RIG = preload("res://science/original_kombi_rig.gd")
const KOMBI_FIXTURE = preload("res://science/original_kombi_rig.json")
const KOMBI_BUTTON := [["Read original Kombi resource plan", "Return to pickup"], ["Ler plano de recursos original da Kombi", "Voltar à picape"]]
const KOMBI_NOTE := ["Detached planning only; not HIST-06 geometry, acceptance or live acquisition.", "Apenas planejamento; não altera geometria, aceitação ou aquisição de HIST-06."]
const PICKUP_RIG = preload("res://science/original_pickup_rig.gd")
const PICKUP_RIG_FIXTURE = preload("res://science/original_pickup_rig.json")
const PICKUP_RIG_BUTTON := [["Read original pickup rig", "Return to engineering van"], ["Ler configuração original da picape", "Voltar à van de engenharia"]]
const PICKUP_RIG_NOTE := ["Detached model only. No live steering, acquisition, or survey approval.", "Apenas modelo de referência. Não altera direção, aquisição nem aprovação de levantamento."]
const VAN_RIG = preload("res://science/original_van_rig.gd")
const VAN_RIG_FIXTURE = preload("res://science/original_van_rig.json")
const VAN_RIG_BUTTON := [["Read original engineering van rig", "Return to fleet catalog"], ["Ler configuração original da van", "Voltar ao catálogo da frota"]]
const VAN_RIG_NOTE := ["Prepared reference only. No vehicle purchase, unlock, mascot retirement or survey approval.", "Apenas referência preparada. Não compra, desbloqueia veículos, aposenta Gimbalina nem aprova levantamentos."]
const EXPOSURE_TOPIC := 21
const CITY_CLEAN = preload("res://science/original_city_lens_cleaning.gd")
const CITY_CLEAN_FIXTURE = preload("res://science/original_city_lens_cleaning.json")
const CITY_CLEAN_TOGGLE := [["Read original stopped cleaning", "Return to shutter weather"], ["Ler limpeza original da lente", "Voltar à chuva no disparo"]]
const CITY_CLEAN_NOTE := ["Prepared received-event example. No native warning, controls, photos or mission approval.", "Exemplo preparado de eventos recebidos. Não altera alertas, controles, fotos ou aprovação."]
const CITY_LENS = preload("res://science/original_city_camera_environment.gd")
const CITY_LENS_FIXTURE = preload("res://science/original_city_camera_environment.json")
const CITY_LENS_TOGGLE := [["Read original city lens model", "Return to exposure"], ["Ler modelo original da lente", "Voltar à exposição"]]
const CITY_LENS_NOTE := ["Prepared original example only. No live weather, photos or mission approval.", "Apenas exemplo preparado do original. Não altera clima, fotos ou aprovação de missão."]
const WORKSHOP_VOICES_TOPIC := 23
const FIELD_DISPATCH_TOPIC := 24
const L6_CLOCK = preload("res://science/original_l6_scan_clock.gd")
const L6_CLOCK_FIXTURE = preload("res://science/original_l6_scan_clock.json")
const L6_CLOCK_TOGGLE := [["Read original L6 scan clock", "Return to cloud storage"], ["Ler relógio de varredura L6 original", "Voltar ao armazenamento"]]
const L6_CLOCK_NOTE := ["Reference schedule only. Primary rays are not accepted returns or scientific density.", "Apenas referência de programação. Raios primários não são retornos aceitos nem densidade científica."]
const OCTREE = preload("res://science/original_octree_store.gd")
const OCTREE_FIXTURE = preload("res://science/original_octree_store.json")
const OCTREE_PREFLIGHT = preload("res://science/original_octree_preflight.json")
const OCTREE_TOGGLE := [["Read original cloud storage", "Return to L4 fan"], ["Ler armazenamento original da nuvem", "Voltar ao leque L4"]]
const OCTREE_NOTE := ["48 B cache: 1 fits, 2 rejected; prior revision kept. 65537 fit a chunk-sized budget. Visual cap is not QC. Reference only; no live cloud or approval.", "Cache de 48 B: 1 cabe, 2 rejeitados; revisão mantida. 65537 cabem com orçamento de um chunk. Limite visual não é CQ. Referência, sem nuvem real ou aprovação."]
const LIDAR_PREVIEW_TOPIC := 25
const BORESIGHT_TOPIC := 26
const BORESIGHT_ARCHIVE = preload("res://campaign/geopedia_boresight.json")
const BORESIGHT_NOTE := [
	"Normals to vertical planes have no vertical component. This example does not calibrate the mount.",
	"As normais a planos verticais não têm componente vertical. O exemplo não calibra a montagem.",
]
const L4_FAN_REFERENCE = preload("res://campaign/original_l4_facade_fan.json")
const L4_FAN_TOGGLE := [["Read canonical L4 scan geometry", "Return to LiDAR preview"], ["Ler geometria canônica do L4", "Voltar à prévia LiDAR"]]
const L4_FAN_NOTE := ["Original L4 geometry (D-14). This reference does not run a scanner or change mission acceptance.", "Geometria original do L4 (D-14). A referência não opera scanner nem altera aprovação de missão."]
const LIDAR_PREVIEW = preload("res://campaign/original_lidar_preview_diagnostic.json")
const LIDAR_PREVIEW_TITLE := ["LiDAR: what the city preview counts", "LiDAR: o que a prévia da cidade conta"]
const LIDAR_PREVIEW_RATES := ["Nominal / scheduled primary rays per second", "Raios primários nominais / programados por segundo"]
const LIDAR_PREVIEW_LIMIT := [
	"The display keeps up to %s preview points. Hiding the cloud pauses updates to that display buffer, not acquisition. Its existing points stay in the buffer.",
	"A tela conserva até %s pontos da prévia. Ocultar a nuvem pausa a atualização do buffer de exibição, não a aquisição. Os pontos já presentes são mantidos.",
]
const LIDAR_PREVIEW_NOTE := [
	"Van example: the preview selects 8 of 32 channels. These counts do not measure coverage, accepted returns, storage limits or FPS.",
	"Exemplo da van: a prévia escolhe 8 de 32 canais. As contagens não medem cobertura, retornos aceitos, limite de armazenamento nem FPS.",
]
const WORKSHOP_VOICES = preload("res://campaign/original_workshop_cues.json")
const FIELD_DISPATCH = preload("res://campaign/original_field_dispatch.json")
const ACTIVITY_ARCHIVE_LABELS := [
	["Engineer Arnaldo · Original workshop dialogue", "Engenheiro Arnaldo · Diálogo original na oficina"],
	["Original field activity dispatch", "Orientações originais das atividades de campo"],
]
const FIELD_RADIO_LABELS := ["Radio Dispatch", "Rádio Despacho"]
const ACTIVITY_ARCHIVE_NOTES := [
	["Reading does not run calibration, switch modes, or make a payment.",
		"A leitura não executa calibração, muda o modo nem faz pagamentos."],
	["The five seconds are for a landmark, not the RTK fix timer. Reading starts neither.",
		"Os cinco segundos são para o marco, não para a fixação RTK. A leitura não inicia nenhuma das duas atividades."],
]
const LEVER_ARM_TOPIC := 22
const LEVER_ARM_ARCHIVE = preload("res://campaign/geopedia_lever_arm.json")
const TEST_TRACK_CUE = preload("res://campaign/original_test_track_cue.json")
const LEVER_ARM_NOTE := [
	"Engineer Arnaldo · Original dialogue\n%s\nA return pass alone does not prove the calibration is observable.",
	"Engenheiro Arnaldo · Diálogo original\n%s\nUma passada de retorno não prova a observabilidade da calibração.",
]
const EXPOSURE_ARCHIVE = preload("res://campaign/geopedia_exposure.json")
const EXPOSURE_NOTE := [
	"Shared facade example: 3.20 px at 30 m/s and 0.32 px at 3 m/s with 1/125 s exposure. The 2 px check applies only to this fixture.",
	"Exemplo de fachada: 3,20 px a 30 m/s e 0,32 px a 3 m/s com exposição de 1/125 s. O limite de 2 px vale só neste exemplo.",
]
const PRIVACY_TOPIC := 20
const PRIVACY_ARCHIVE = preload("res://campaign/geopedia_privacy.json")
const PRIVACY_SELECTION = preload("res://campaign/hist_01_selected_privacy_reference.json")
const PRIVACY_REVIEW = preload("res://science/hist_01_selected_privacy_reference.gd")
const PRIVACY_NOTE := [
	"Example: a fictional 3×2 thumbnail. Only (1,0) and (1,1), counted from zero, are darkened. The raw capture stays unchanged.",
	"Exemplo: uma miniatura fictícia 3×2. Só (1,0) e (1,1), contados a partir de zero, são escurecidos. O registro bruto não muda.",
]
const HIST03_VOICES_TOPIC := 19
const HIST03_VOICES = preload("res://campaign/hist03_original_voices.json")
const HIST03_BRIEFING = preload("res://campaign/hist03_original_briefing.json")
const HIST03_SUMMARY_TOGGLE := [
	["Original contract summary", "Back to original dialogue"],
	["Resumo original do contrato", "Voltar ao diálogo original"],
]
const HIST03_NOTE := [
	"Original briefing only. This does not start HIST-03, disclose checkpoint locations, or unlock anything.",
	"Apenas briefing original. Não inicia o HIST-03, revela pontos de checagem nem desbloqueia nada.",
]
const HIST03_SPEAKERS := {
	"inspetora_bia": ["Inspector Bia", "Inspetora Bia"],
	"dona_clara": ["Dona Clara", "Dona Clara"],
	"eng_arnaldo": ["Engineer Arnaldo", "Engenheiro Arnaldo"],
}
const MENTOR_TOPIC := 13
const MENTOR_CATALOG = preload("res://campaign/campaign_mentor_voices.json")
const RESPONSE_CATALOG = preload("res://campaign/original_campaign_response_voices.json")
const COMMISSIONER_CATALOG = preload("res://campaign/original_campaign_commissioners.json")
const CHAPTER_CATALOG = preload("res://campaign/original_campaign_cutscenes.json")
const CHAPTER_TOGGLE := [["Original chapter recordings", "Back to campaign voices"], ["Gravações originais dos capítulos", "Voltar às vozes da campanha"]]
const CHAPTER_NOTE := ["Original recording metadata only. No scene is played, no waiting, unlock, award or mission completion.", "Apenas metadados da gravação original. Não reproduz cena nem gera espera, desbloqueio, recompensa ou conclusão de missão."]

const COMMISSIONER_NAMES := {"city_hall": ["City Hall", "Prefeitura"], "university": ["University", "Universidade"]}
const COMMISSIONER_SPEAKERS := {"dona_clara": ["Dona Clara", "Dona Clara"],
	"eng_arnaldo": ["Engineer Arnaldo", "Engenheiro Arnaldo"],
	"inspetora_bia": ["Inspector Bia", "Inspetora Bia"], "mestre_bastos": ["Mestre Bastos", "Mestre Bastos"]}

const RESPONSE_TOGGLE := [["Original mission responses", "Back to campaign voices"], ["Respostas originais das missões", "Voltar às vozes da campanha"]]
const RESPONSE_NEXT := ["Next mission", "Próxima missão"]
const RESPONSE_NOTE := ["Original recording preview, not live mission status. No failure, Calm Route, reward or delivery is triggered.", "Prévia de gravação original, não é o estado atual. Não aciona reprovação, Rota Calma, recompensa nem entrega."]
const MENTOR_NOTE := [
	"Original dialogue only. No contract, calibration, or survey approval.",
	"Diálogo original. Não aceita contrato, calibra equipamento nem aprova levantamento.",
]
const MENTOR_NAMES := [
	["Dona Clara", "Arnaldo", "Inspector Bia"],
	["Dona Clara", "Arnaldo", "Inspetora Bia"],
]
const ORLA = preload("res://campaign/orla_tropica_radio.json")
const ORLA_NEXT := ["Next program", "Próximo programa"]
const LOCAL_RADIO = preload("res://campaign/original_radio_locales.json")
const LOCAL_RADIO_NEXT := ["Next station", "Próxima estação"]
const LOCAL_RADIO_TOGGLE := [
	["Original radio subtitles", "Back to the waterfront program"],
	["Legendas originais de rádio", "Voltar ao programa da Orla"],
]
const LOCAL_RADIO_NOTES := [
	["Original localized subtitles, separate from Helena’s campaign broadcast. No audio or survey changes.",
		"The host corrects the fictional caller. The 2 km line does not change RTK eligibility or dwell.",
		"Original localized subtitles. Reading them does not recalibrate the camera or start a survey."],
	["Legendas originais localizadas, separadas da transmissão da Professora Helena. Não alteram áudio nem levantamentos.",
		"O locutor corrige o ouvinte fictício. A fala dos 2 km não altera a elegibilidade nem o tempo RTK.",
		"Legendas originais localizadas. Ler não recalibra a câmera nem inicia um levantamento."],
]
const HISTORIC_MARKS = preload("res://campaign/historical_geodesy_reference.json")
const MARKS_NOTE := [
	"Read only. No occupation recorded or control certified.",
	"Somente consulta. Não registra ocupação nem certifica o controle.",
]
const DISPATCH_ARCHIVE = preload("res://campaign/dispatch_payphone.json")
const DISPATCH_TEXT := [
	["Read original payphone archive", "Return to São Datum News",
		"Original street sign: %s", "Original prompt: %s", "Original no-offer message: %s",
		"Archive only. These original keys do not accept contracts in this screen."],
	["Ler arquivo original do orelhão", "Voltar ao Noticiário de São Datum",
		"Placa original da rua: %s", "Comando original: %s", "Mensagem original sem oferta: %s",
		"Somente consulta. As teclas originais não aceitam contratos nesta tela."],
]
const NEWS = preload("res://campaign/sao_datum_news.json")
const NEWS_LANGUAGES := ["en-US", "pt-BR"]
const NEWS_ANCHOR := ["Anchor Lucas", "Locutor Lucas"]
const NEWS_NEXT := ["Next bulletin", "Próximo boletim"]
const Detours = preload("res://science/city_detour_reference.gd")
const CITY_ROUTE_ROWS := [0, 2, 3]
const CITY_TEXT := [
	["Try the next closure",
		"Main lane closed: the bypass connects both ends. Maximum event time in this example: %d physical seconds.",
		"Only bridge closed: no detour. The event is refused.",
		"An earlier event closed the main lane. Closing the bypass too leaves no route.",
		"At %d s the marathon has ended, but the lane stays closed until the Trio ends at %d s.",
		"Pigeon record: at %d s Calm City removes threats without resetting time. Switching it off does not rearm the event. At %d s the closure ends. Stored clutter %s is not a measured error rate."],
	["Testar a próxima interdição",
		"Via principal fechada: o desvio liga as duas pontas. Neste exemplo, o evento dura no máximo %d segundos reais.",
		"Única ponte fechada: não há desvio. O evento é recusado.",
		"Um evento anterior fechou a via principal. Fechar também o desvio deixa o trajeto sem saída.",
		"Aos %d s, a maratona já acabou, mas a via fica fechada até o trio terminar aos %d s.",
		"Registro de pombos: aos %d s, Cidade calma retira ameaças sem reiniciar o tempo. Desativá-la não rearma o evento. Aos %d s termina a interdição. O parâmetro %s não é uma taxa de erro medida."],
]
const PARK_SPRINT_TOPIC := 12
const PARK_PHOTO = preload("res://campaign/proc_parque_offers.json")
const PARK_PHOTO_LABELS := [
	["Compare the separate park photo job", "Back to Gimbalina’s Park Sprint", "Next prepared review",
		"An insurer’s calm photography job in Old Center. It is not the sprint.",
		"Assigned benches: %s. Review evidence: %s.",
		"Area %s%%, usable photos %s%%. %s",
		"Prepared review passed.", "Prepared review did not pass.",
		"Missing bench(es): %s.", "Area below 85%%.", "Usable photos below 80%%.",
		"Privacy redaction missing.", "Delivery format invalid.",
		"Practice only. Does not start or pay a contract."],
	["Comparar com o trabalho fotográfico do parque", "Voltar ao Desafio da Gimbalina", "Próximo exemplo de CQ",
		"Uma seguradora encomendou fotos no Centro Antigo, em rota tranquila. É separado do desafio.",
		"Bancos designados: %s. Bancos no exemplo: %s.",
		"Área %s%%, fotos válidas %s%%. %s",
		"Exemplo aprovado.", "Exemplo reprovado.",
		"Banco(s) faltante(s): %s.", "Área abaixo de 85%%.", "Fotos válidas abaixo de 80%%.",
		"Falta mascaramento de privacidade.", "Formato de entrega inválido.",
		"Apenas prática. Não inicia nem paga um contrato."],
]
const FLEET_CATALOG = preload("res://campaign/fleet_cosmetic_catalog.json")
const FLEET_GROUPS := ["paint", "sticker", "horn"]
const FLEET_GROUP_NAMES := [["Paints", "Stickers", "Horns"], ["Pinturas", "Adesivos", "Buzinas"]]
const FLEET_ITEM_NAMES := {
	"paint_geodetic_yellow": ["Geodetic yellow", "Amarelo geodésico"],
	"paint_cobalt_fleet": ["Cobalt fleet", "Azul-cobalto da frota"],
	"paint_terracotta_stripe": ["Terracotta stripe", "Faixa terracota"],
	"sticker_compass_rose": ["Compass rose", "Rosa dos ventos"],
	"sticker_gnss_badge": ["GNSS badge", "Emblema GNSS"],
	"sticker_chicken_mascot": ["Chicken mascot", "Mascote Gimbalina"],
	"horn_standard": ["Standard", "Padrão"],
	"horn_cackle": ["Chicken cackle", "Cacarejo"],
	"horn_air_chime": ["Air chime", "Buzina a ar"],
}
# The same synthetic measurements as the shared HIST-03 relative-pair witnesses.
const SIDEWALK_REFS := {"curb": [0, 0, 0.15], "back": [1.5, 2, 0.25], "foot": [0, 0, 0]}
const SIDEWALK_PAIRS := [
	{"from": "curb", "to": "back", "measure": "horizontal_distance"},
	{"from": "foot", "to": "curb", "measure": "height_difference"},
]
const SIDEWALK_CASES := [
	{"curb": [0.5, -0.4, 0.45], "back": [2, 1.6, 0.55], "foot": [0.5, -0.4, 0.3]},
	{"curb": [0, 0, -0.15], "back": [1.5, 2, 0.25], "foot": [0, 0, 0]},
]
const SIDEWALK_TEXT := [
	["Try the next sidewalk measurement",
		"All points shift together. Width stays 2.50 m and curb rise stays +0.15 m.",
		"The curb is now below its foot: −0.15 m. Width still reads 2.50 m.",
		"Combined error: %s m. %s the 0.20 m limit.", "Within", "Above"],
	["Testar a próxima medição de calçada",
		"Todos os pontos se deslocam juntos. A largura fica em 2,50 m e a altura em +0,15 m.",
		"O topo fica abaixo do pé da guia: −0,15 m. A largura ainda mede 2,50 m.",
		"Erro combinado: %s m. %s do limite de 0,20 m.", "Dentro", "Acima"],
]
# Imaginary training target. Neither these rays nor their result are mission data.
const PRACTICE_VIEWS := [
	{"feature_id": "manhole_01", "sample_id": "west", "qualified": true, "origin": [-1.5, -5.0, 1.4], "direction": [1.5, 5.0, -1.4]},
	{"feature_id": "manhole_01", "sample_id": "repeat", "qualified": true, "origin": [-1.5, -5.0, 1.4], "direction": [1.5, 5.0, -1.4]},
	{"feature_id": "manhole_01", "sample_id": "east", "qualified": true, "origin": [1.5, -5.0, 1.4], "direction": [-1.5, 5.0, -1.4]},
]
const PARALLAX_TEXT := [
	["Try the next camera view",
		"First photo: %d/1 points. One ray gives a direction, not a distance.",
		"Same position again: %d/1 points. A second file is not a second angle.",
		"Move 3 m sideways: %d/1 points. The two forward rays now meet at a usable angle."],
	["Testar a próxima vista da câmera",
		"Primeira foto: %d/1 pontos. Um raio indica a direção, mas não a distância.",
		"Mesma posição: %d/1 pontos. Outro arquivo não dá outro ângulo.",
		"Mova 3 m para o lado: %d/1 pontos. Os dois raios se cruzam à frente, com ângulo suficiente."],
]
# Original HIST-02 teaching case only; no game clock, save, or live weather API.
const RAIN_TOPIC := 5
const HIST02_SUMMARY = preload("res://campaign/hist02_original_briefing.json")
const HIST02_VOICES = preload("res://campaign/hist02_original_voices.json")
const HIST02_TITLE := ["Lost storm drains: original briefing", "Bueiros Perdidos: briefing original"]
const HIST02_TOGGLE := [
	["Read the original briefing", "Back to the example clock"],
	["Ler o briefing original", "Voltar ao relógio do exemplo"],
]
const HIST02_NOTE := [
	"Original briefing. “Afternoon” is the original wording; in the clock example, rain starts three hours after acceptance. No mission starts here.",
	"Briefing original. “Tarde” é a fala original; no exemplo do relógio, a chuva começa três horas depois do aceite. Nenhuma missão é iniciada.",
]
const LESSON_ACCEPTED := 22 * 3600
const LESSON_ONSET := LESSON_ACCEPTED + int(Rain.DELAY_GAME_SECONDS)
const LESSON_DUE := LESSON_ACCEPTED + 6 * 3600
const LESSON_EXPIRY := LESSON_ACCEPTED + 7 * 3600 + 30 * 60
const LESSON_SAMPLES := [LESSON_ONSET - 60, LESSON_ONSET, LESSON_DUE, LESSON_EXPIRY, LESSON_EXPIRY + 1]
const LESSON_TEXT := [
	["Step through the example clock",
		"%s: Before rain. The assignment is active.",
		"%s: Rain starts. You can still collect usable photos.",
		"%s: Delivery is due. The assignment has not expired.",
		"%s: Last eligible instant if the delivery passes quality checks.",
		"%s: The original assignment has expired."],
	["Avançar o relógio do exemplo",
		"%s: Ainda não chove. A missão está ativa.",
		"%s: Começa a chover. Ainda é possível obter fotos utilizáveis.",
		"%s: É o prazo de entrega. A missão ainda não expirou.",
		"%s: Último instante para uma entrega que passe no controle de qualidade.",
		"%s: A missão original expirou."],
]
const STORY := "res://campaign/story_briefing.tscn"
const STRINGS := [
	[
		["São Datum Local Frame & Map Projections",
			"Invented local offsets [e, n, u]: A [%.1f, %.1f, %.1f] m; B [%.1f, %.1f, %.1f] m.",
			"Subtract the origin from logged [E, N, h] first. São Datum is fictional: it has no EPSG code or real UTM zone."],
		["Ellipsoidal (h) vs Orthometric (H) Heights",
			"Both: h = %.3f m. A: N_g = %.3f m, H = %.3f m. B: N_g = %.3f m, H = %.3f m.",
			"H = h − N_g. B is %.3f m lower in H, even though both points have the same scene-local vertical offset."],
		["Control Targets vs Independent Checkpoints",
			"Control observations contribute to the fit. Independent checks test the result after fitting.",
			"A point used as control can no longer count as an independent check. No mission reference is disclosed here."],
		["Coverage & Field vs Official QC",
			"Green on the field map is provisional. Prepared HIST-01 example: 76/80 valid cells (95%), but only 19/20 facades have valid image evidence.",
			"The 90% area gate passes. The separate required-facade gate fails. Neither check alone approves the contract."],
		["Consecutive Frame Overlap",
			"At 2 Hz, 10 m × 2 m teaching footprints overlap 70%, 60%, and 50% at 6, 8, and 10 m/s respectively.",
			"Divide the shared area by the larger footprint. Missing geometry is not zero overlap. The scooter's 60% minimum applies to required strips only."],
		["Rain and Camera Exposure",
			"In original HIST-02, accept at 22:00 and rain starts at 01:00 the next day. It does not depend on how many photos you took.",
			"Rain can make photos unusable. Slow down, try a shorter exposure, and retake blurred views. Fewer usable views can fail quality checks; rain alone does not."],
		["Two Views and Parallax",
			"Try a simulated drain survey. Repeating a clear photo from the same position does not supply depth.",
			"Move sideways and aim at the same target. The smaller angle between the sight lines must be at least 5°, and the point must be in front of both cameras."],
		["Sidewalk Width and Curb Height",
			"Measure width on the horizontal plane. For curb height, subtract the foot’s elevation from the top’s elevation.",
			"Try two independent-check examples. Passing this one test does not approve a delivery."],
		["Time synchronization",
			"Query the pose at sensor time plus the estimated offset. Outside the recorded trajectory there is no usable pose.",
			"On a straight pass, a pose 0.02 s too late shifts 0.20 m forward at 10 m/s, but only 0.10 m at 5 m/s. A mount 0.20 m too far forward shifts 0.20 m at either speed."],
		["", "", ""], # Prepared original camera rack move.
		["Fictional factions of São Datum",
			"Crooked Benchmark Syndicate · Cement Cartel · Old Map Mob · Flat Earth Society · EasyMap Inc.",
			"The neighborhood association is not a faction. It is the legitimate contact for survey permission on the relevant contract. A reference does not start an encounter or approve a survey."],
		["Geodesy FM · Professor Helena",
			"Glass-fronted buildings can reflect GNSS signals. In turns, account for the calibrated separation between the antenna and camera.",
			"A confirmed stop can give the filter a zero-velocity observation. A traffic light alone does not prove a stop."],
		["Gimbalina’s Park Sprint",
			"Elias and Gimbalina take on a 200 m Central Park slalom. Cross three gates between the start and finish lines. The run-up does not count.",
			"Keep both head angles within ±5° for at least 95% of samples. The original bicycle earns gold through 20 s or silver through 24 s. Quick runs pay no Coords."],
		["", "", ""], # Original mentor dialogue.
		["", "", ""], # Original waterfront radio transcripts.
		["", "", ""], # Original bilingual historical survey marks.
		["", "", ""], # São Datum News, read from the pinned bilingual catalog.
		["City events and detours",
			"Trio Elétrico, a street marathon and a pigeon flock can interrupt a route. Keep an open path for the survey.",
			"These are prepared examples. They do not start an event, close a road, or plan an actual mission."],
		["Original fleet catalog", "",
			"Original reference prices only. Nothing to buy or equip here. Paints, stickers and horns do not change survey results."],
		["HIST-03 · Accessible sidewalk", "", ""],
		["", "", ""], # Original privacy reference.
		["", "", ""], # Original exposure reference.
		["", "", ""], # Original lever-arm reference.
		["", "", ""], # Original workshop dialogue.
		["", "", ""], # Original field activity dispatch.
		["", "", ""], # Original LiDAR preview diagnostic.
		["", "", ""], # Original boresight article.
		["Previous", "Next", "Português", "Back to Story", "Reference only. No mission, reward, or progress changes."],
	],
	[
		["Frame Local de São Datum e Projeções",
			"Deslocamentos locais fictícios [e, n, u]: A [%.1f, %.1f, %.1f] m; B [%.1f, %.1f, %.1f] m.",
			"Primeiro, subtraia a origem das coordenadas [E, N, h] registradas. São Datum é fictício: não tem código EPSG nem fuso UTM real."],
		["Altitudes Elipsoidal (h) e Ortométrica (H)",
			"Nos dois pontos: h = %.3f m. A: N_g = %.3f m, H = %.3f m. B: N_g = %.3f m, H = %.3f m.",
			"H = h − N_g. B tem H %.3f m menor, mesmo com deslocamentos verticais locais iguais."],
		["Pontos de Controle vs Checkpoints Independentes",
			"As observações de controle entram no ajuste. Os pontos independentes verificam o resultado após o ajuste.",
			"Um ponto de controle não pode contar como verificação independente. Nenhuma referência da missão é revelada aqui."],
		["Cobertura de Campo vs CQ Oficial",
			"Verde no mapa de campo é provisório. Exemplo preparado de HIST-01: 76/80 células válidas (95%), mas só 19/20 fachadas têm evidência fotográfica válida.",
			"O critério de área (90%) passa. O de fachadas exigidas falha. Nenhum deles, isoladamente, aprova o contrato."],
		["Sobreposição Entre Quadros Consecutivos",
			"A 2 Hz, retângulos didáticos de 10 m × 2 m se sobrepõem em 70%, 60% e 50% a 6, 8 e 10 m/s, respectivamente.",
			"Divida a área comum pela área do maior retângulo. Geometria ausente não é sobreposição zero. O mínimo de 60% da motoneta vale só nas faixas exigidas."],
		["Chuva e Exposição da Câmera",
			"No HIST-02 original, aceite às 22:00 e a chuva começa à 01:00 do dia seguinte. Isso não depende do número de fotos.",
			"A chuva pode inutilizar fotos. Reduza a velocidade, teste uma exposição mais curta e refaça as fotos borradas. O que pode reprovar é a falta de fotos utilizáveis, não a chuva por si só."],
		["Duas Vistas e Paralaxe",
			"Teste uma vistoria simulada. Repetir uma foto nítida da mesma posição não dá informação de profundidade.",
			"Mova-se para o lado e mire no mesmo alvo. O menor ângulo entre as visadas deve ser de pelo menos 5°, e o ponto deve estar à frente das duas câmeras."],
		["Largura da Calçada e Altura da Guia",
			"Meça a largura no plano horizontal. Para a altura, subtraia a cota do pé da guia da cota do topo.",
			"Teste dois exemplos com pontos de verificação independentes. Passar neste teste não aprova a entrega."],
		["Sincronização temporal",
			"Consulte a pose no tempo do sensor mais o offset estimado. Fora da trajetória registrada, não há pose utilizável.",
			"Em linha reta, consultar a pose 0,02 s depois desloca 0,20 m para a frente a 10 m/s e 0,10 m a 5 m/s. Um suporte 0,20 m à frente desloca 0,20 m nas duas velocidades."],
		["", "", ""], # Prepared original camera rack move.
		["Facções fictícias de São Datum",
			"Sindicato do Marco Torto · Cartel do Cimento · Máfia do Mapa Velho · Sociedade da Terra Plana · MapaFácil S/A",
			"A associação do bairro não é uma facção. É o contato legítimo para autorizar a coleta do contrato correspondente. Esta ficha não inicia um encontro nem aprova um levantamento."],
		["Geodésia FM · Professora Helena",
			"Prédios envidraçados podem refletir sinais GNSS. Nas curvas, considere a separação calibrada entre a antena e a câmera.",
			"Uma parada confirmada pode fornecer uma observação de velocidade zero ao filtro. O semáforo sozinho não comprova a parada."],
		["Desafio da Gimbalina",
			"Elias e Gimbalina encaram 200 m de slalom no Parque Central. São três portões entre a largada e a chegada. A aproximação não conta.",
			"Mantenha os dois ângulos da cabeça dentro de ±5° em pelo menos 95% das amostras. Na bicicleta original, ouro até 20 s e prata até 24 s. A prova rápida não paga Coords."],
		["", "", ""], # Original mentor dialogue.
		["", "", ""], # Original waterfront radio transcripts.
		["", "", ""], # Original bilingual historical survey marks.
		["", "", ""], # São Datum News, read from the pinned bilingual catalog.
		["Eventos e desvios na cidade",
			"Trio elétrico, maratona e bando de pombos podem interromper o caminho. Mantenha um trajeto livre para o levantamento.",
			"São exemplos preparados. Não iniciam eventos, não fecham ruas nem planejam uma missão real."],
		["Catálogo original da frota", "",
			"Preços de referência. Aqui não se compra nem se equipa nada. Pinturas, adesivos e buzinas não alteram o levantamento."],
		["HIST-03 · Calçada acessível", "", ""],
		["", "", ""], # Original privacy reference.
		["", "", ""], # Original exposure reference.
		["", "", ""], # Original lever-arm reference.
		["", "", ""], # Original workshop dialogue.
		["", "", ""], # Original field activity dispatch.
		["", "", ""], # Original LiDAR preview diagnostic.
		["", "", ""], # Original boresight article.
		["Anterior", "Próxima", "English", "Voltar à história", "Somente consulta. Não altera missões, recompensas nem progresso."],
	],
]

@onready var _panel: VBoxContainer = $Center/Content
var _topic := 0
var _language := 0
var _forecast_step := -1
var _hist02_briefing := false
var _hist03_summary := false
var _timing_article := false
var _drift_article := false
var _navigation_map_article := false
var _navigation_start_article := false
var _entry_rig_article := false
var _rig_overlap_article := false
var _lidar_article := false
var _lidar_returns := false
var _l4_fan_article := false
var _octree_article := false
var _l6_clock_article := false
var _city_lens_article := false
var _city_clean_article := false
var _lidar_material_article := false
var _dmi_article := false
var _dmi_numeric_page := 0
var _imu_article := false
var _bench_article := false
var _helena_archive := false
var _gnss_base := false
var _differential_page := 0
var _parallax_step := -1
var _sidewalk_step := -1
var _rmse_article := false
var _city_step := -1
var _van_rig_article := false
var _pickup_rig_article := false
var _kombi_rig_article := false
var _news_bulletin := 0
var _dispatch_archive := false
var _orla_program := 0
var _mentor_responses := false
var _chapter_open := false
var _chapter_mission := 0
var _mentor_mission := 0
var _local_radio_open := false
var _local_radio_station := 0
var _park_photo_open := false
var _park_photo_case := 0
var _faction_open := false
var _calm_policy_open := false
var _faction_index := 0
var _palette: HBoxContainer


func _ready() -> void:
	_panel.get_node("Navigation/Previous").pressed.connect(_move.bind(-1))
	_panel.get_node("Navigation/Next").pressed.connect(_move.bind(1))
	_panel.get_node("Navigation/Language").pressed.connect(_toggle_language)
	_panel.get_node("Navigation/Glossary").pressed.connect(_open_glossary)
	_panel.get_node("Back").pressed.connect(_leave)
	_panel.get_node("Forecast").pressed.connect(_forecast_advance)
	_panel.get_node("RelatedArticle").pressed.connect(_toggle_related_article)
	_panel.get_node("ChapterRecording").pressed.connect(_toggle_chapter_archive)
	_panel.get_node("CalmPolicyReference").pressed.connect(_toggle_calm_policy)
	_panel.get_node("RigOverlapDiagnostic").pressed.connect(_toggle_rig_overlap)
	_panel.get_node("L4FanDiagnostic").pressed.connect(_toggle_l4_fan)
	_panel.get_node("LidarMaterialDiagnostic").pressed.connect(_toggle_lidar_material)
	_panel.get_node("Navigation/DifferentialExamples").pressed.connect(_advance_differential_example)
	_panel.get_node("DrainagePractice").pressed.connect(_open_drainage_practice)
	if get_tree().has_meta("drainage_practice_return"):
		_language = int(bool(get_tree().get_meta("drainage_practice_return")))
		get_tree().remove_meta("drainage_practice_return")
		_topic = PARALLAX_TOPIC
	if get_tree().has_meta("glossary_return_topic"):
		_topic = int(get_tree().get_meta("glossary_return_topic"))
		_language = int(get_tree().get_meta("glossary_language", 0))
		get_tree().remove_meta("glossary_return_topic")
		get_tree().remove_meta("glossary_language")
	_panel.get_node("Back").grab_focus()
	_present()


func _open_glossary() -> void:
	get_tree().set_meta("glossary_return_topic", _topic)
	get_tree().set_meta("glossary_language", _language)
	get_tree().change_scene_to_file("res://campaign/original_glossary.tscn")


func _open_drainage_practice() -> void:
	get_tree().set_meta("drainage_practice_language", _language == 1)
	get_tree().change_scene_to_file("res://campaign/hist_02_two_pass_practice.tscn")


func _move(step: int) -> void:
	_topic = posmod(_topic + step, STRINGS[_language].size() - 1)
	_present()


func _toggle_language() -> void:
	_language = 1 - _language
	_present()


func _toggle_lidar_material() -> void:
	if _topic != COVERAGE_TOPIC or not _lidar_returns:
		return
	_lidar_material_article = not _lidar_material_article
	_present()


func _toggle_l4_fan() -> void:
	if _topic != LIDAR_PREVIEW_TOPIC:
		return
	_l4_fan_article = not _l4_fan_article
	_present()


func _toggle_rig_overlap() -> void:
	if _topic != OVERLAP_TOPIC or _entry_rig_article:
		return
	_rig_overlap_article = not _rig_overlap_article
	_present()


func _toggle_chapter_archive() -> void:
	if _topic != MENTOR_TOPIC or _mentor_responses:
		return
	_chapter_open = not _chapter_open
	_present()


func _toggle_calm_policy() -> void:
	if _topic == EXPOSURE_TOPIC and _city_lens_article:
		_city_clean_article = not _city_clean_article
		_present()
		return
	if _topic == RACK_TOPIC and _dmi_article and not _imu_article:
		_dmi_numeric_page = posmod(_dmi_numeric_page + 1,3)
		_present()
		return
	if _topic == LIDAR_PREVIEW_TOPIC and _octree_article:
		_l6_clock_article = not _l6_clock_article
		_present()
		return
	if _topic == FLEET_TOPIC and _van_rig_article and _pickup_rig_article:
		_kombi_rig_article = not _kombi_rig_article
		_present()
		return
	if _topic != FACTIONS_TOPIC or _faction_open:
		return
	_calm_policy_open = not _calm_policy_open
	_present()


func _toggle_related_article() -> void:
	if _topic == EXPOSURE_TOPIC:
		_city_lens_article = not _city_lens_article
		_city_clean_article = false
		_present()
		return
	if _topic == LIDAR_PREVIEW_TOPIC and _l4_fan_article:
		_octree_article = not _octree_article
		_l6_clock_article = false
		_present()
		return
	if _topic == FLEET_TOPIC:
		_van_rig_article = not _van_rig_article
		_pickup_rig_article = false
		_kombi_rig_article = false
		_present()
	elif _topic == FACTIONS_TOPIC and not _calm_policy_open:
		_faction_open = not _faction_open
		_present()
	elif _topic == PARK_SPRINT_TOPIC:
		_park_photo_open = not _park_photo_open
		_present()
	elif _topic == RAIN_TOPIC:
		_hist02_briefing = not _hist02_briefing
		_present()
	elif _topic == RACK_TOPIC and _dmi_article:
		_imu_article = not _imu_article
		_dmi_numeric_page = 0
		_present()
	elif _topic == RACK_TOPIC and not _dmi_article:
		_bench_article = not _bench_article
		_present()
	elif _topic == OVERLAP_TOPIC:
		_entry_rig_article = not _entry_rig_article
		_present()
	elif _topic == COVERAGE_TOPIC:
		_lidar_article = not _lidar_article
		_present()
	elif _topic == TIMING_TOPIC:
		if _navigation_map_article:
			_navigation_start_article = not _navigation_start_article
		else:
			_drift_article = not _drift_article
			_navigation_map_article = false
			_navigation_start_article = false
		_present()
	elif _topic == HELENA_TOPIC and not _helena_archive:
		_gnss_base = not _gnss_base
		_differential_page = 0
		_present()
	elif _topic == MENTOR_TOPIC:
		_mentor_responses = not _mentor_responses
		_present()
	elif _topic == ORLA_TOPIC:
		_local_radio_open = not _local_radio_open
		_present()
	elif _topic == SIDEWALK_TOPIC:
		_rmse_article = not _rmse_article
		_present()
	elif _topic == HIST03_VOICES_TOPIC:
		_hist03_summary = not _hist03_summary
		_present()
	elif _topic == NEWS_TOPIC:
		_dispatch_archive = not _dispatch_archive
		_present()


func _preview_count(value: int) -> String:
	var digits := str(value)
	return digits.insert(digits.length() - 3, "," if _language == 0 else ".")


func _present() -> void:
	_panel.get_node("Navigation/Glossary").text = "Glossário (G)" if _language == 1 else "Glossary (G)"
	var faction_reading := _topic == FACTIONS_TOPIC and _faction_open
	var calm_reading := _topic == FACTIONS_TOPIC and _calm_policy_open
	if _palette != null:
		_palette.visible = faction_reading
	# Keep the longer bilingual archive within the original keyboard viewport.
	var original_drainage := _topic == RAIN_TOPIC and _hist02_briefing
	var summary := _panel.get_node("ContractSummary") as Label
	summary.visible = original_drainage
	var gnss_reading := _topic == HELENA_TOPIC and _gnss_base
	var compact := (_topic == RACK_TOPIC and (_dmi_article or _bench_article)) or _topic == TIMING_TOPIC \
		or _topic == NEWS_TOPIC or _topic == LIDAR_PREVIEW_TOPIC or (_topic == COVERAGE_TOPIC and _lidar_returns) \
		or (_topic == RAIN_TOPIC and _hist02_briefing) or (_topic == OVERLAP_TOPIC and (_entry_rig_article or _rig_overlap_article))
	_panel.custom_minimum_size.x = 744.0 if gnss_reading else 680.0
	# Make space for the Sidewalk summary button without shrinking the dialogue.
	var spacing := 6 if _topic == FACTIONS_TOPIC or (_topic == MENTOR_TOPIC and _mentor_responses) or _topic == PARALLAX_TOPIC or _topic == HIST03_VOICES_TOPIC or original_drainage or (_topic == PARK_SPRINT_TOPIC and _park_photo_open) else (2 if gnss_reading else (8 if compact else 12))
	if _topic == COVERAGE_TOPIC and _lidar_returns:
		spacing = 5
	if _topic == MENTOR_TOPIC:
		spacing = 3 # Keep commissioner and speaker context inside the existing viewport.
	if _topic == LIDAR_PREVIEW_TOPIC or _topic == EXPOSURE_TOPIC:
		spacing = 5
	if _topic == FLEET_TOPIC and _van_rig_article:
		spacing = 5
	if _topic == RACK_TOPIC and _dmi_article:
		spacing = 3 if _imu_article else 0 # Keep the additional DMI exercise button inside the viewport.
	_panel.add_theme_constant_override("separation", spacing)
	var pages: Array = STRINGS[_language]
	var labels: Array = pages.back()
	var row: Array = STRINGS[_language][_topic]
	var title: String = row[0]
	var example: String = row[1]
	var explanation: String = row[2]
	if _topic < 2:
		var origin := PackedFloat64Array([500000.0, 7400000.0, 100.0])
		var a_enu := PackedFloat64Array([500000.0, 7400000.0, 112.5])
		var b_enu := PackedFloat64Array([500100.0, 7400200.0, 112.5])
		var a := Frame.to_local(a_enu, origin)
		var b := Frame.to_local(b_enu, origin)
		if _topic == 0:
			# Godot X/Y/Z is e/u/−n. Display the documented e/n/u order.
			example = example % [a.x, 0.0 - a.z, a.y, b.x, 0.0 - b.z, b.y]
		else:
			var ag := 10.0 + 0.001 * a.x - 0.0005 * a.z
			var bg := 10.0 + 0.001 * b.x - 0.0005 * b.z
			var ah := a_enu[2] - ag
			var bh := b_enu[2] - bg
			example = example % [a_enu[2], ag, ah, bg, bh]
			explanation = explanation % (ah - bh)
	elif calm_reading:
		var data := CALM_POLICY.prepared_example()
		if _language == 0:
			title = "Calm City and calm contracts"
			example = "%d queued cues before protection; %d after enabling Calm City. A dog stops after %.1f s without resetting elapsed time." % [data.pending_before, data.pending_protected, data.dog_elapsed_s]
			explanation = "Turning off Calm City leaves calm-contract protection active. After both modes are off, %d old cues return." % data.old_events_released
		else:
			title = "Cidade calma e contratos calmos"
			example = "%d avisos pendentes antes da proteção; %d após ligar Cidade calma. O cão para após %s s sem zerar o tempo." % [data.pending_before, data.pending_protected, ("%.1f" % data.dog_elapsed_s).replace(".", ",")]
			explanation = "Desligar Cidade calma mantém a proteção do contrato calmo. Ao desligar ambos, %d avisos antigos retornam." % data.old_events_released
	elif faction_reading:
		var faction: Dictionary = FACTION_IDENTITY.data.factions[_faction_index]
		var name: Dictionary = FACTION_NAMES.data.factions[_faction_index]
		assert(faction.id == name.id)
		title = name.name[NEWS_LANGUAGES[_language]]
		example = "%s · %s / %s" % [faction.code, faction.emblem.primary_hex, faction.emblem.secondary_hex]
		var label: String = ["Fictional emblem", "Símbolo fictício"][_language]
		explanation = "%s: %s\n%s: %s\n%s: %s" % [label, faction.emblem.key,
			["Regions (original IDs)", "Regiões (IDs originais)"][_language], ", ".join(faction.primary_region_ids),
			["Clues (original IDs)", "Pistas (IDs originais)"][_language], ", ".join(faction.narrative_clue_keys)]
		_show_faction_palette(faction.emblem)
	elif _topic == PARK_SPRINT_TOPIC and _park_photo_open:
		var fixture: Dictionary = PARK_PHOTO.data
		title = fixture.title[NEWS_LANGUAGES[_language]]
		example = PARK_PHOTO_LABELS[_language][3]
		explanation = _park_photo_example()
	elif _topic == RACK_TOPIC:
		if _bench_article:
			var bench_locale: String = NEWS_LANGUAGES[_language]
			var bench: Dictionary = BENCH_ARTICLE.data.article
			title = bench.title[bench_locale]
			example = bench.example[bench_locale]
			explanation = "%s\n\n%s" % [bench.unit_effect[bench_locale], bench.model_limit[bench_locale]]
		elif _dmi_article and not _imu_article and _dmi_numeric_page > 0:
			if _dmi_numeric_page == 1:
				var dry := DMI_NUMERIC.wheel(DMI_CASES.data.cases[0],DMI_CASES.data.constants)
				var wet := DMI_NUMERIC.wheel(DMI_CASES.data.cases[5],DMI_CASES.data.constants)
				var locked := DMI_NUMERIC.wheel(DMI_CASES.data.cases[9],DMI_CASES.data.constants)
				var ratio := roundi(wet.longitudinal_variance_m2_s2/dry.longitudinal_variance_m2_s2)
				title = ["Original wheel DMI observations","Observações DMI originais da roda"][_language]
				example = ["10 m/s, +0.5%% scale bias: dry %.2f m/s; 20%% wet slip %.2f m/s." % [dry.measured_speed_m_s,wet.measured_speed_m_s],
					"10 m/s, viés +0,5%%: seco %s m/s; 20%% derrapagem %s m/s." % [("%.2f"%dry.measured_speed_m_s).replace(".",","),("%.2f"%wet.measured_speed_m_s).replace(".",",")]][_language]
				explanation = ["Wet lockup: true 8 m/s, observed %.0f m/s. Sigma 0.02 → 0.10 m/s; variance ×%d. Noise draw remains 0.02z, not 0.10z." % [locked.measured_speed_m_s,ratio],
					"Roda travada: 8 m/s reais, observados %.0f m/s. Sigma 0,02 → 0,10 m/s; variância ×%d. Ruído continua 0,02z, não 0,10z." % [locked.measured_speed_m_s,ratio]][_language]
			else:
				var sequence := DMI_NUMERIC.zupt(ZUPT_CASES.data.scenarios[0],ZUPT_CASES.data.constants)
				var interruption := DMI_NUMERIC.zupt(ZUPT_CASES.data.scenarios[8],ZUPT_CASES.data.constants)
				var skid := DMI_NUMERIC.zupt(ZUPT_CASES.data.scenarios[9],ZUPT_CASES.data.constants)
				assert(not sequence[0].triggered and sequence[1].triggered and interruption[1].duration_s==0.0 and not skid[0].triggered)
				title = ["Original ZUPT evidence sequence","Sequência original de evidência ZUPT"][_language]
				example = ["39 × 0.05 s = %.2f s: no update; 40 = %.2f s: trigger. One failed sample resets the timer." % [sequence[0].duration_s,sequence[1].duration_s],
					"39 × 0,05 s = %s s: não atualiza; 40 = %s s: dispara. Uma falha zera o tempo." % [("%.2f"%sequence[0].duration_s).replace(".",","),("%.2f"%sequence[1].duration_s).replace(".",",")]][_language]
				explanation = ["Strict: |speed| <0.05 m/s, gyro norm <0.01 rad/s, |force norm − g| <0.1 m/s². A locked wheel with gyro 0.02 rad/s fails." ,
					"Estrito: |velocidade| <0,05 m/s, norma do giro <0,01 rad/s, |norma da força − g| <0,1 m/s². Roda travada com giro 0,02 rad/s falha."][_language]
		elif _dmi_article:
			var locale: String = NEWS_LANGUAGES[_language]
			var original: Dictionary = IMU_ARTICLE.data.article if _imu_article else DMI_ARTICLE.data.article
			title = original.title[locale]
			example = original.example[locale]
			explanation = "%s\n\n%s" % [original.unit_effect[locale], original.model_limit[locale]]
		else:
			var item := _rack_revision_text()
			title = item[0]
			example = item[1]
			explanation = item[2]
	elif _topic == SIDEWALK_TOPIC and _rmse_article:
		var locale: String = NEWS_LANGUAGES[_language]
		var original: Dictionary = RMSE_ARCHIVE.data.article
		title = original.title[locale]
		example = original.example[locale]
		explanation = "%s\n\n%s" % [original.unit_effect[locale], original.model_limit[locale]]
	elif _topic == BORESIGHT_TOPIC:
		var locale: String = NEWS_LANGUAGES[_language]
		var article: Dictionary = BORESIGHT_ARCHIVE.data.article
		title = article.title[locale]
		example = article.example[locale]
		explanation = "%s\n\n%s" % [article.unit_effect[locale], article.model_limit[locale]]
	elif _topic == LIDAR_PREVIEW_TOPIC and _octree_article and _l6_clock_article:
		var a := L6_CLOCK.schedule(L6_CLOCK_FIXTURE.data.schedule_cases[0])
		var b := L6_CLOCK.schedule(L6_CLOCK_FIXTURE.data.schedule_cases[1])
		var c := L6_CLOCK.schedule(L6_CLOCK_FIXTURE.data.schedule_cases[2])
		assert(a.scan_times_s == b.scan_times_s and b.scan_times_s == c.scan_times_s)
		title = ["Original L6 physical scan clock", "Relógio físico de varredura L6 original"][_language]
		example = ["20/60/120 FPS for 2 s: %d/%d/%d render ticks; %d scans, %d scheduled primary rays. 5 Hz, 3200 rays/scan.", "20/60/120 FPS por 2 s: %d/%d/%d quadros; %d varreduras, %d raios primários programados. 5 Hz, 3200 raios/varredura."][_language] % [a.render_ticks,b.render_ticks,c.render_ticks,a.scan_count,a.scheduled_primary_rays]
		explanation = ["%d expired dynamic epochs; static scans remain. Nearest snapshot must be within 50 ms + 1 ns; first exact tie wins. Missing trajectory pose is not extrapolated.", "%d épocas dinâmicas expiradas; varreduras estáticas permanecem. Snapshot mais próximo: até 50 ms + 1 ns; empate exato mantém o primeiro. Pose ausente não é extrapolada."][_language] % a.expired_snapshot_epochs
	elif _topic == LIDAR_PREVIEW_TOPIC and _octree_article:
		var plan := OCTREE.chunks(150000)
		var leaf_pages := OCTREE.overflow(6000)
		var verified := OCTREE.digest(OCTREE.serialize(OCTREE_FIXTURE.data.records)) == OCTREE_FIXTURE.data.sha256
		assert(verified)
		var preflight: Array = OCTREE.replay_admission(OCTREE_PREFLIGHT.data.revision_cases[0])
		assert(preflight.size()==3 and preflight[0].accepted and not preflight[1].accepted and preflight[1].revision==preflight[0].revision and OCTREE.admission(65537,3145728,"48")==true)
		title = ["Original point-cloud storage", "Armazenamento original da nuvem"][_language]
		example = ["150000 points: %d + %d + %d records in three chunks. First chunk: %d bytes (48 bytes/record). SHA-256 example verified.", "150000 pontos: %d + %d + %d registros em três chunks. Primeiro: %d bytes (48 bytes/registro). Exemplo SHA-256 verificado."][_language] % [plan.sizes[0],plan.sizes[1],plan.sizes[2],plan.bytes[0]]
		explanation = ["Depth-16 leaf: %d + %d overflow, no lost points. Visual cap %d; scientific queries retain original binary64 coordinates and inclusive bounds.", "Folha de profundidade 16: %d + %d excedentes, sem perdas. Limite visual %d; consultas científicas preservam coordenadas binárias de 64 bits e limites inclusivos."][_language] % [leaf_pages.primary,leaf_pages.overflow_pages[0],OCTREE.visual_budget(500000)]
	elif _topic == LIDAR_PREVIEW_TOPIC and _l4_fan_article:
		var fan_record: Dictionary = L4_FAN_REFERENCE.data
		var ground: Dictionary = fan_record.sample_ground
		var wall: Dictionary = fan_record.sample_facade
		var forward := "%.2f" % ground.expected_forward_m
		var wall_range := "%.2f" % wall.expected_range_m
		if _language == 0:
			title = "Canonical L4 Façade-Facing Fan"
			example = "%d rays per line, %d lines/s. Azimuth −90° to +90°, elevation −0.15 rad (about 8.6° below horizontal). Sensor axes: X forward, Y left, Z up." % [fan_record.profile.samples_per_line,fan_record.profile.lines_per_s]
			explanation = "At 2 m height, the near-front ray hits level ground about %s m forward. A left-side façade 4 m away is reached at range %s m. This is the original façade-facing fan, not a downward profiler." % [forward,wall_range]
		else:
			title = "Leque Canônico do L4 Voltado às Fachadas"
			example = "%d raios por linha, %d linhas/s. Azimute −90° a +90°, elevação −0,15 rad (cerca de 8,6° abaixo da horizontal). Eixos: X frente, Y esquerda, Z cima." % [fan_record.profile.samples_per_line,fan_record.profile.lines_per_s]
			explanation = "A 2 m de altura, o raio quase frontal atinge o solo a cerca de %s m à frente. A fachada esquerda a 4 m é atingida a %s m de alcance. É o leque original para fachadas, não um perfilador voltado para baixo." % [forward.replace(".",","),wall_range.replace(".",",")]
	elif _topic == LIDAR_PREVIEW_TOPIC:
		title = LIDAR_PREVIEW_TITLE[_language]
		var lines := PackedStringArray([LIDAR_PREVIEW_RATES[_language]])
		for profile: Dictionary in LIDAR_PREVIEW.data.profiles:
			lines.append("%s L%d: %s / %s" % [String(profile.platform).capitalize(), int(profile.grade),
				_preview_count(int(profile.nominal_primary_rays_s)), _preview_count(int(profile.scheduled_preview_primary_rays_s))])
		example = "\n".join(lines)
		explanation = LIDAR_PREVIEW_LIMIT[_language] % _preview_count(int(LIDAR_PREVIEW.data.display_capacity_points))
	elif _topic == WORKSHOP_VOICES_TOPIC or _topic == FIELD_DISPATCH_TOPIC:
		var locale: String = NEWS_LANGUAGES[_language]
		var is_field := _topic == FIELD_DISPATCH_TOPIC
		var cues: Array = FIELD_DISPATCH.data.cues if is_field else WORKSHOP_VOICES.data.cues
		title = ACTIVITY_ARCHIVE_LABELS[int(is_field)][_language]
		example = cues[0].text[locale]
		explanation = cues[1].text[locale]
		if is_field:
			example = "%s: %s" % [FIELD_RADIO_LABELS[_language], example]
			explanation = "Dona Clara: %s" % explanation
	elif _topic == LEVER_ARM_TOPIC:
		var locale: String = NEWS_LANGUAGES[_language]
		var lever: Dictionary = LEVER_ARM_ARCHIVE.data.article
		title = lever.title[locale]
		example = lever.example[locale]
		explanation = "%s\n\n%s" % [lever.unit_effect[locale], lever.model_limit[locale]]
	elif _topic == EXPOSURE_TOPIC and _city_lens_article and _city_clean_article:
		var r := CITY_CLEAN.sequence(CITY_CLEAN_FIXTURE.data.sequences[1])
		var initial := float(r[0][0])*100.0
		var partial := float(r[1][0])*100.0
		var elapsed := float(r[2][1])
		var cleaned := float(r[5][0])*100.0
		title = "Limpeza persistente da lente" if _language == 1 else "Persistent lens cleaning"
		example = ("Tinta: %.0f%%. Parado 2 s: ainda %.0f%%. Interrupção: contador %.0f s; pedido mantido.
Mais 3 s abaixo de 0,1 m/s: %.0f%%." if _language == 1 else "Paint: %.0f%%. Stopped 2 s: still %.0f%%. Interruption: timer %.0f s; request retained.
Another 3 s below 0.1 m/s: %.0f%%.") % [initial,partial,elapsed,cleaned]
		explanation = "Respingos recebidos: lama 28%, panfleto 35%, pombos 16%. O salvamento preserva a obstrução, não o tempo de limpeza. Chuva instantânea ainda pode obstruir." if _language == 1 else "Received splatters: mud 28%, flyer 35%, pigeons 16%. Save preserves obstruction, not cleaning time. Transient rain can still obstruct."
	elif _topic == EXPOSURE_TOPIC and _city_lens_article:
		var cases: Array = CITY_LENS_FIXTURE.data.cases
		var stopped := float(CITY_LENS.evaluate(cases[2]).effective_obstruction_fraction)*100.0
		var moving := float(CITY_LENS.evaluate(cases[3]).effective_obstruction_fraction)*100.0
		var fast := float(CITY_LENS.evaluate(cases[6]).effective_obstruction_fraction)*100.0
		var paint := float(CITY_LENS.evaluate(cases[9]).effective_obstruction_fraction)*100.0
		title = "Obstrução da lente na cidade" if _language == 1 else "City camera lens obstruction"
		example = ("Chuva máxima: parado %.0f%%; a 2 m/s %.0f%%; a 7 m/s %.0f%%.
Com 45%% de tinta a 2 m/s: %.0f%%." if _language == 1 else "Full rain: stopped %.0f%%; at 2 m/s %.0f%%; at 7 m/s %.0f%%.
With 45%% paint at 2 m/s: %.0f%%.") % [stopped,moving,fast,paint]
		explanation = "Chuva instantânea, não acumulada. Acima de 20% reprova o critério de obstrução. Exatamente 20% não garante aprovação geral da imagem." if _language == 1 else "Rain is instantaneous, not accumulated. Above 20% fails the obstruction criterion. Exactly 20% does not guarantee overall image acceptance."
	elif _topic == EXPOSURE_TOPIC:
		var exposure_locale: String = NEWS_LANGUAGES[_language]
		var exposure: Dictionary = EXPOSURE_ARCHIVE.data.article
		title = exposure.title[exposure_locale]
		example = exposure.example[exposure_locale]
		explanation = "%s\n\n%s" % [exposure.unit_effect[exposure_locale], exposure.model_limit[exposure_locale]]
	elif _topic == PRIVACY_TOPIC:
		var privacy_locale: String = NEWS_LANGUAGES[_language]
		var privacy: Dictionary = PRIVACY_ARCHIVE.data.article
		title = privacy.title[privacy_locale]
		example = privacy.example[privacy_locale]
		explanation = "%s\n\n%s" % [privacy.unit_effect[privacy_locale], privacy.model_limit[privacy_locale]]
	elif _topic == RAIN_TOPIC and _hist02_briefing:
		var language: String = NEWS_LANGUAGES[_language]
		var quotes: Array[String] = []
		for beat: Dictionary in HIST02_VOICES.data.beats:
			if beat.previewable and HIST03_SPEAKERS.has(beat.speaker_id):
				quotes.append("%s: %s" % [HIST03_SPEAKERS[beat.speaker_id][_language], beat.text[language]])
		title = HIST02_TITLE[_language]
		summary.text = HIST02_SUMMARY.data.locales[language].summary
		example = "\n".join(quotes.slice(0, 2))
		explanation = "\n".join(quotes.slice(2))
	elif _topic == HIST03_VOICES_TOPIC and _hist03_summary:
		var receipt: Dictionary = HIST03_BRIEFING.data.locales[NEWS_LANGUAGES[_language]]
		title = receipt.title
		example = receipt.summary
		explanation = ""
	elif _topic == HIST03_VOICES_TOPIC:
		var locale: String = NEWS_LANGUAGES[_language]
		var lines: Array[String] = []
		for beat: Dictionary in HIST03_VOICES.data.beats:
			# The delivery line is earned in the playable mission, not in Geopédia.
			if beat.previewable and HIST03_SPEAKERS.has(beat.speaker_id):
				lines.append("%s: %s" % [HIST03_SPEAKERS[beat.speaker_id][_language], beat.text[locale]])
		example = "\n".join(lines.slice(0, 2))
		explanation = "\n".join(lines.slice(2))
	elif _topic == FLEET_TOPIC:
		if _van_rig_article and _pickup_rig_article and _kombi_rig_article:
			var rig := KOMBI_RIG.configure(KOMBI_FIXTURE.data.configuration_cases[0])
			var trip := KOMBI_RIG.replay(KOMBI_FIXTURE.data.corridor_cases[0])
			var heavy := KOMBI_RIG.replay(KOMBI_FIXTURE.data.corridor_cases[1])
			var unload := KOMBI_RIG.replay(KOMBI_FIXTURE.data.corridor_cases[2])
			title = ["Original tactical Kombi", "Kombi tática original"][_language]
			example = ["Level 4: %d mounts, %d W, 23.38 kg. L4, tactical IMU, DMI and panorama; no dual heading.\n5.6 km at supplied 8000 returns/s: %d/4000 storage units.", "Nível 4: %d montagens, %d W, 23,38 kg. L4, IMU tática, DMI e panorama; sem duplo GNSS.\n5,6 km a 8000 retornos/s informados: %d/4000 unidades."][_language] % [rig.mount_count,rig.power_w,trip.peak_storage]
			explanation = ["7.2 km at 12000 returns/s: %d units, overflow. A 45 s unload lowers peak to %d; total %d s. Supplied rates are not nominal L4 rays.", "7,2 km a 12000 retornos/s: %d unidades, excede capacidade. Descarregar por 45 s reduz pico a %d; total %d s. Taxas informadas não são raios nominais L4."][_language] % [heavy.peak_storage,unload.peak_storage,unload.elapsed_s]
		elif _van_rig_article and _pickup_rig_article:
			var rig := PICKUP_RIG.configure(5)
			var four := PICKUP_RIG.step(PICKUP_RIG_FIXTURE.data.step_cases[1])
			var two := PICKUP_RIG.step(PICKUP_RIG_FIXTURE.data.step_cases[2])
			assert(two.stalled)
			var mass := "%.2f" % (float(rig.weight_g)/1000.0)
			var distance := "%.3f" % four.distance_m
			title = ["Original 4WD pickup rig", "Configuração original da picape 4x4"][_language]
			example = ["Level 5: %d mounts, %d W, %s kg. Dual L5 LiDAR, dual GNSS, IMU, DMI and camera.",
				"Nível 5: %d montagens, %d W, %s kg. Dois LiDAR L5, GNSS duplo, IMU, DMI e câmera."][_language] % [rig.mount_count,rig.power_w,mass if _language == 0 else mass.replace(".",",")]
			explanation = ["Prepared wet slope: in 0.2 s, 4WD moves %s m while 2WD stalls. The dry case has less slip; these are model results, not measured traction.",
				"Rampa molhada preparada: em 0,2 s, 4x4 avança %s m e 4x2 não avança. O caso seco tem menos derrapagem; resultados do modelo, não tração medida."][_language] % (distance if _language == 0 else distance.replace(".",","))
		elif _van_rig_article:
			var rig := VAN_RIG.configure(6)
			var trip := VAN_RIG.replay(VAN_RIG_FIXTURE.data.replay_cases[0])
			var mass := ("%.2f" % (float(rig.weight_g)/1000.0))
			title = ["Original engineering MMS van", "Van MMS de engenharia original"][_language]
			example = ["Level 6: %d mounts, %d W, %s kg. Dual L6 LiDAR and pavement cameras, GNSS, IMU, DMI and panorama.",
				"Nível 6: %d montagens, %d W, %s kg. Dois LiDAR L6 e câmeras de pavimento, GNSS, IMU, DMI e panorama."][_language] % [rig.mount_count,rig.power_w,mass if _language == 0 else mass.replace(".",",")]
			explanation = ["Gimbalina retires happily as dashboard mascot. No injury, stress or stabilization error; bobble is visual only.\nReplay: %d m, %d m/s speed cap, %d storage units.",
				"Gimbalina se aposenta feliz como mascote do painel. Sem lesão, estresse ou erro de estabilização; balanço apenas visual.\nReprodução: %d m, limite de %d m/s, %d unidades de armazenamento."][_language] % [trip.distance_m,trip.peak_speed_mps,trip.consumed_storage]
		else:
			example = _fleet_catalog_lines()
	elif _topic == NEWS_TOPIC:
		var locale: String = NEWS_LANGUAGES[_language]
		if _dispatch_archive:
			var archive: Dictionary = DISPATCH_ARCHIVE.data.localized[locale]
			var labels_for_phone: Array = DISPATCH_TEXT[_language]
			title = archive.speaker
			example = labels_for_phone[2] % archive.beacon
			explanation = "%s\n\n%s" % [labels_for_phone[3] % archive.prompt, labels_for_phone[4] % archive.unavailable]
		else:
			var bulletin: Dictionary = NEWS.data.bulletins[_news_bulletin]
			title = "%s · %s" % [NEWS.data.station[locale], NEWS_ANCHOR[_language]]
			example = bulletin.headline[locale]
			explanation = bulletin.text[locale]
	elif _topic == MENTOR_TOPIC and _chapter_open:
		var chapter: Dictionary = CHAPTER_CATALOG.data.missions[_chapter_mission]
		var chapter_locale: String = NEWS_LANGUAGES[_language]
		title = "%s · %s" % [chapter.mission_id, ["Original chapter recording", "Gravação original do capítulo"][_language]]
		example = "%s: %s" % [["Narrator", "Narrador"][_language], chapter.text[chapter_locale]]
		explanation = ["Act %d · Original fallback: %d s · Skippable", "Ato %d · Duração original de reserva: %d s · Pode ser pulada"][_language] % [chapter.act, chapter.fallback_seconds]
	elif _topic == MENTOR_TOPIC and _mentor_responses:
		var cue_locale: String = NEWS_LANGUAGES[_language]
		var mission: Dictionary = RESPONSE_CATALOG.data.missions[_mentor_mission]
		var lines: Array[String] = []
		for cue: Dictionary in mission.cues:
			lines.append("%s: %s" % [HIST03_SPEAKERS[cue.speaker_id][_language], cue.text[cue_locale]])
		title = "%s · %s" % [mission.mission_id, ["Original mission responses", "Respostas originais da missão"][_language]]
		example = lines[0]
		explanation = "%s\n\n%s" % [lines[1], lines[2]]
	elif _topic == MENTOR_TOPIC:
		var cue_locale: String = NEWS_LANGUAGES[_language]
		var lines: Array[String] = []
		for i in MENTOR_CATALOG.data.cues.size():
			lines.append("%s: %s" % [MENTOR_NAMES[_language][i], MENTOR_CATALOG.data.cues[i].text[cue_locale]])
		title = ["São Datum campaign voices", "Vozes da campanha de São Datum"][_language]
		example = lines[0]
		explanation = "%s\n\n%s" % [lines[1], lines[2]]
	elif _topic == HELENA_TOPIC and _gnss_base:
		var gnss_locale: String = NEWS_LANGUAGES[_language]
		var base: Dictionary = GNSS_BASE.data.article
		title = base.title[gnss_locale]
		example = base.example[gnss_locale]
		explanation = "%s\n\n%s" % [base.unit_effect[gnss_locale], base.model_limit[gnss_locale]]
		if _differential_page > 0:
			var worked := _differential_example()
			title = worked[0]
			example = worked[1]
			explanation = worked[2]
	elif _topic == HELENA_TOPIC and _helena_archive:
		var locale: String = NEWS_LANGUAGES[_language]
		var catalog: Dictionary = HELENA_ARCHIVE.data
		title = "%s · %s" % [catalog.station[locale], catalog.host[locale]]
		example = catalog.cues[0].text[locale]
		explanation = "%s\n\n%s" % [catalog.cues[1].text[locale], catalog.cues[2].text[locale]]
	elif _topic == ORLA_TOPIC:
		var radio_locale: String = NEWS_LANGUAGES[_language]
		if _local_radio_open:
			var station: Dictionary = LOCAL_RADIO.data.stations[_local_radio_station]
			title = station.label.text[radio_locale]
			example = station.cues[0].text[radio_locale]
			explanation = "%s\n\n%s" % [station.cues[1].text[radio_locale], station.cues[2].text[radio_locale]]
		else:
			var title_card: Dictionary = ORLA.data.programs[_orla_program]
			title = "%s · DJ Sol" % ORLA.data.station[radio_locale]
			example = title_card.heading[radio_locale]
			explanation = title_card.transcript[radio_locale]
	elif _topic == MARKS_TOPIC:
		var historic_locale: String = NEWS_LANGUAGES[_language]
		var article: Dictionary = HISTORIC_MARKS.data.article
		title = article.title[historic_locale]
		example = article.example[historic_locale]
		explanation = "%s\n\n%s" % [article.unit_effect[historic_locale], article.model_limit[historic_locale]]
	elif _topic == OVERLAP_TOPIC and _rig_overlap_article:
		var rows: Array = RIG_OVERLAP_REFERENCE.data.cases
		var good: Dictionary = rows[0]
		var bad: Dictionary = rows[1]
		var missing: Dictionary = rows[2]
		var zero: Dictionary = rows[5]
		var percent := func(value: float) -> int: return roundi(value * 100.0)
		var numbers := [percent.call(good.expected_pair_overlap[0]), percent.call(good.expected_pair_overlap[1]),
			percent.call(good.expected_original_mean), percent.call(bad.expected_pair_overlap[0]),
			percent.call(bad.expected_pair_overlap[1]), percent.call(bad.expected_original_mean)]
		if _language == 0:
			title = "Original Rig Overlap Diagnostic"
			example = "Pairs %d%% / %d%%: mean %d%%, passes.\nPairs %d%% / %d%%: mean %d%%, fails; one pair is below 60%%." % numbers
			explanation = "%d%% / missing: mean %d%%, original summary passes but evidence is incomplete. Two missing pairs or one sample give no measurable pair; disjoint geometry measures %d%%. All three fail the original summary." % [percent.call(missing.expected_pair_overlap[0]), percent.call(missing.expected_original_mean), percent.call(zero.expected_pair_overlap[0])]
		else:
			title = "Diagnóstico Original de Sobreposição"
			example = "Pares %d%% / %d%%: média %d%%, passa.\nPares %d%% / %d%%: média %d%%, falha; um par está abaixo de 60%%." % numbers
			explanation = "%d%% / ausente: média %d%%, resumo original passa, mas a evidência é incompleta. Dois pares ausentes ou uma amostra não dão par mensurável; geometrias disjuntas medem %d%%. Os três falham no resumo original." % [percent.call(missing.expected_pair_overlap[0]), percent.call(missing.expected_original_mean), percent.call(zero.expected_pair_overlap[0])]
	elif _topic == OVERLAP_TOPIC and _entry_rig_article:
		var reference: Dictionary = ENTRY_RIG_REFERENCE.data
		var modes: Array = reference.cases
		var rate := int(reference.common.rate_hz)
		if _language == 0:
			title = "Original Entry Camera Rigs"
			example = "Walking/cart: one forward camera, %d units. Bicycle: helmet camera, %d m range, %d units. Scooter: front and rear cameras, %d units." % [modes[0].storage_capacity_units, modes[2].sensors[0].range_m, modes[2].storage_capacity_units, modes[3].storage_capacity_units]
			explanation = "Each camera runs at %d Hz. Four prepared polls give %d samples for one camera or %d for the scooter. The rear camera looks backward; front and rear lever arms are +0.65 m and −0.65 m in body X." % [rate, modes[0].expected_samples, modes[3].expected_samples]
		else:
			title = "Configurações Originais das Câmeras"
			example = "A pé/carrinho: uma câmera frontal, %d unidades. Bicicleta: câmera no capacete, alcance %d m, %d unidades. Scooter: câmeras dianteira e traseira, %d unidades." % [modes[0].storage_capacity_units, modes[2].sensors[0].range_m, modes[2].storage_capacity_units, modes[3].storage_capacity_units]
			explanation = "Cada câmera opera a %d Hz. Quatro instantes preparados dão %d amostras para uma câmera ou %d para a scooter. A traseira olha para trás; os braços são +0,65 m e −0,65 m no eixo X do veículo." % [rate, modes[0].expected_samples, modes[3].expected_samples]
	elif _topic == COVERAGE_TOPIC and _lidar_returns and _lidar_material_article:
		var record: Dictionary = LIDAR_MATERIAL_REFERENCE.data
		var mats: Array = record.materials
		var percent := func(value: float) -> int: return roundi(value * 100.0)
		var ratios: Array[String] = []
		for material: Dictionary in mats:
			ratios.append("%d%%/%d%%" % [percent.call(material.normal_return_probability), percent.call(material.transmission_factor)])
		var grazing: int = percent.call(record.probability_cases[1].expected_probability)
		var normal: int = percent.call(record.probability_cases[0].expected_probability)
		var trace: Array = record.vegetation_trace.expected_after_transmissions
		var rain: Dictionary = record.ranges[1]
		var threshold: int = percent.call(record.constants.minimum_residual_energy)
		var spurious: int = percent.call(record.constants.rain_spurious_rate)
		var tail := "%.1f" % (float(trace[2])*100.0)
		if _language == 0:
			title = "Original LiDAR Material Response"
			example = "Normal return / transmission: asphalt %s, concrete %s, metal %s; glass %s, water %s, vegetation %s." % ratios
			explanation = "Concrete: %d%% normal vs %d%% grazing. Vegetation leaves %d%%, %d%%, then %s%% energy; below %d%%, stop. Rain reduces %d m to %d m; simulated spurious rate %d%%." % [normal, grazing, percent.call(trace[0]), percent.call(trace[1]), tail, threshold, rain.nominal_m, rain.expected_m, spurious]
		else:
			title = "Resposta Original dos Materiais no LiDAR"
			example = "Retorno normal / transmissão: asfalto %s, concreto %s, metal %s; vidro %s, água %s, vegetação %s." % ratios
			explanation = "Concreto: %d%% normal contra %d%% rasante. Vegetação deixa %d%%, %d%% e depois %s%% de energia; abaixo de %d%%, para. Chuva reduz %d m a %d m; taxa espúria simulada %d%%." % [normal, grazing, percent.call(trace[0]), percent.call(trace[1]), tail.replace(".", ","), threshold, rain.nominal_m, rain.expected_m, spurious]
	elif _topic == COVERAGE_TOPIC and _lidar_returns:
		var returns_locale: String = NEWS_LANGUAGES[_language]
		var returns: Dictionary = LIDAR_RETURNS.data.article
		title = returns.title[returns_locale]
		example = returns.example[returns_locale]
		explanation = "%s\n\n%s" % [returns.unit_effect[returns_locale], returns.model_limit[returns_locale]]
	elif _topic == COVERAGE_TOPIC and _lidar_article:
		var lidar_locale: String = NEWS_LANGUAGES[_language]
		var lidar: Dictionary = LIDAR_ARTICLE.data.article
		title = lidar.title[lidar_locale]
		example = lidar.example[lidar_locale]
		explanation = "%s\n\n%s" % [lidar.unit_effect[lidar_locale], lidar.model_limit[lidar_locale]]
	elif _topic == TIMING_TOPIC and _drift_article and _navigation_map_article and _navigation_start_article:
		var eligible: Dictionary = ORIGINAL_NAV_START.data.cases[2]
		var stale: Dictionary = ORIGINAL_NAV_START.data.cases[3]
		var dt := (float(eligible.current_fix.time_ms) - float(eligible.earlier_fix.time_ms)) / 1000.0
		var old_dt := (float(stale.current_fix.time_ms) - float(stale.earlier_fix.time_ms)) / 1000.0
		var v: Array = eligible.velocity_enu_mps
		title = NAV_START_TITLE[_language]
		example = NAV_START_EXAMPLE[_language] % [_rack_number(dt, "%.2f"), int(v[0]), int(v[1]), int(v[2])]
		explanation = NAV_START_LIMIT[_language] % _rack_number(old_dt, "%.2f")
	elif _topic == TIMING_TOPIC and _drift_article and _navigation_map_article:
		var limits: Dictionary = ORIGINAL_NAV_MAP.data.limits
		var example_trace: Dictionary = ORIGINAL_NAV_MAP.data.cases[0]
		title = NAV_MAP_TITLE[_language]
		example = NAV_MAP_EXAMPLE[_language] % [roundi(1000.0 / float(limits.trail_interval_ms)),
			roundi(float(example_trace.physical_duration_ms) / 1000.0), int(example_trace.retained_points),
			_rack_number(float(example_trace.first_retained_ms) / 1000.0, "%.1f"),
			_rack_number(float(example_trace.last_retained_ms) / 1000.0, "%.1f")]
		explanation = NAV_MAP_LIMIT[_language]
	elif _topic == TIMING_TOPIC and _drift_article:
		var locale: String = NEWS_LANGUAGES[_language]
		var drift: Dictionary = DRIFT_REFERENCE.data.article
		title = drift.title[locale]
		example = drift.example[locale]
		explanation = "%s\n\n%s" % [drift.unit_effect[locale], drift.model_limit[locale]]
	elif _topic == TIMING_TOPIC and _timing_article:
		var timing_locale: String = NEWS_LANGUAGES[_language]
		var timing: Dictionary = TIMING_REFERENCE.data.text[timing_locale]
		title = timing.title
		example = timing.example
		explanation = "%s\n\n%s" % [timing.unit_effect, timing.model_limit]
	_panel.get_node("Heading").text = "Geopédia · %d/%d" % [_topic + 1, pages.size() - 1]
	_panel.get_node("Card").text = title
	_panel.get_node("Example").text = example
	_panel.get_node("Explanation").text = explanation
	_panel.get_node("Navigation/Previous").text = labels[0]
	_panel.get_node("Navigation/Next").text = labels[1]
	_panel.get_node("Navigation/Language").text = labels[2]
	_panel.get_node("Back").text = labels[3]
	_panel.get_node("Note").text = MARKS_NOTE[_language] if _topic == MARKS_TOPIC else labels[4]
	if _topic == FACTIONS_TOPIC:
		_panel.get_node("Note").text = CALM_NOTE[_language] if calm_reading else (FACTION_NOTE[_language] if faction_reading else PORT_FOREMAN_NOTE[_language] % PORT_FOREMAN.data.cue.text[NEWS_LANGUAGES[_language]])
	if _topic == EXPOSURE_TOPIC:
		_panel.get_node("Note").text = CITY_CLEAN_NOTE[_language] if _city_clean_article else (CITY_LENS_NOTE[_language] if _city_lens_article else EXPOSURE_NOTE[_language])
	if _topic == LIDAR_PREVIEW_TOPIC:
		_panel.get_node("Note").text = L6_CLOCK_NOTE[_language] if _l6_clock_article else (OCTREE_NOTE[_language] if _octree_article else (L4_FAN_NOTE[_language] if _l4_fan_article else LIDAR_PREVIEW_NOTE[_language]))
	if _topic == BORESIGHT_TOPIC:
		_panel.get_node("Note").text = BORESIGHT_NOTE[_language]
	if _topic == WORKSHOP_VOICES_TOPIC or _topic == FIELD_DISPATCH_TOPIC:
		_panel.get_node("Note").text = ACTIVITY_ARCHIVE_NOTES[int(_topic == FIELD_DISPATCH_TOPIC)][_language]
	if _topic == LEVER_ARM_TOPIC:
		_panel.get_node("Note").text = LEVER_ARM_NOTE[_language] % TEST_TRACK_CUE.data.cue.text[NEWS_LANGUAGES[_language]]
	if _topic == PRIVACY_TOPIC:
		_panel.get_node("Note").text = PRIVACY_NOTE[_language] + "\n" + PRIVACY_REVIEW.lesson(PRIVACY_SELECTION.data, _language == 1)
	if _topic == ORLA_TOPIC:
		_panel.get_node("Note").text = LOCAL_RADIO_NOTES[_language][_local_radio_station] if _local_radio_open \
			else ORLA.data.archive_note[NEWS_LANGUAGES[_language]]
	if _topic == MENTOR_TOPIC:
		if _chapter_open:
			_panel.get_node("Note").text = CHAPTER_NOTE[_language]
		elif _mentor_responses:
			var commissioner: Dictionary = COMMISSIONER_CATALOG.data.missions[_mentor_mission]
			assert(commissioner.mission_id == RESPONSE_CATALOG.data.missions[_mentor_mission].mission_id)
			var line: String = ["Client: %s · Proposal/delivery: %s", "Contratante: %s · Proposta/entrega: %s"][_language] % [
				COMMISSIONER_NAMES[commissioner.client_id][_language],
				COMMISSIONER_SPEAKERS[commissioner.proposal_speaker_id][_language]]
			_panel.get_node("Note").text = "%s\n%s" % [line, RESPONSE_NOTE[_language]]
		else:
			_panel.get_node("Note").text = MENTOR_NOTE[_language]
	if _topic == TIMING_TOPIC and _drift_article:
		_panel.get_node("Note").text = NAV_MAP_NOTE[_language] if _navigation_map_article else DRIFT_NOTE[_language]
		if _navigation_start_article:
			_panel.get_node("Note").text = NAV_START_NOTE[_language]
	elif _topic == TIMING_TOPIC and _timing_article:
		_panel.get_node("Note").text = TIMING_REFERENCE.data.display_note[NEWS_LANGUAGES[_language]]
	var practice_button: Button = _panel.get_node("DrainagePractice")
	practice_button.visible = _topic == PARALLAX_TOPIC
	practice_button.text = "Praticar 12 bueiros em duas passagens" if _language == 1 else "Practice all 12 drains in two passes"
	var differential: Button = _panel.get_node("Navigation/DifferentialExamples")
	differential.visible = gnss_reading
	differential.text = DIFFERENTIAL_BUTTON[_language][_differential_page]
	var related: Button = _panel.get_node("RelatedArticle")
	related.visible = _topic == RAIN_TOPIC or _topic == TIMING_TOPIC or _topic == NEWS_TOPIC or _topic == ORLA_TOPIC or (_topic == COVERAGE_TOPIC and not _lidar_returns) \
		or _topic == RACK_TOPIC or (_topic == HELENA_TOPIC and not _helena_archive)
	var material_diagnostic: Button = _panel.get_node("LidarMaterialDiagnostic")
	material_diagnostic.visible = _topic == COVERAGE_TOPIC and _lidar_returns
	material_diagnostic.text = LIDAR_MATERIAL_TOGGLE[_language][int(_lidar_material_article)]
	var l4_diagnostic: Button = _panel.get_node("L4FanDiagnostic")
	l4_diagnostic.visible = _topic == LIDAR_PREVIEW_TOPIC and not _octree_article
	l4_diagnostic.text = L4_FAN_TOGGLE[_language][int(_l4_fan_article)]
	var diagnostic: Button = _panel.get_node("RigOverlapDiagnostic")
	diagnostic.visible = _topic == OVERLAP_TOPIC and not _entry_rig_article
	diagnostic.text = RIG_OVERLAP_TOGGLE[_language][int(_rig_overlap_article)]
	if _topic == EXPOSURE_TOPIC:
		related.visible = true
		related.text = CITY_LENS_TOGGLE[_language][int(_city_lens_article)]
	elif _topic == LIDAR_PREVIEW_TOPIC and _l4_fan_article:
		related.visible = true
		related.text = OCTREE_TOGGLE[_language][int(_octree_article)]
	elif _topic == FLEET_TOPIC:
		related.visible = true
		related.text = VAN_RIG_BUTTON[_language][int(_van_rig_article)]
		if _van_rig_article:
			_panel.get_node("Note").text = KOMBI_NOTE[_language] if _kombi_rig_article else (PICKUP_RIG_NOTE[_language] if _pickup_rig_article else VAN_RIG_NOTE[_language])
	elif _topic == OVERLAP_TOPIC:
		related.visible = not _rig_overlap_article
		if _rig_overlap_article:
			_panel.get_node("Note").text = RIG_OVERLAP_NOTE[_language]
		related.text = ENTRY_RIG_TOGGLE[_language][int(_entry_rig_article)]
		if _entry_rig_article:
			_panel.get_node("Note").text = ENTRY_RIG_NOTE[_language]
	elif _topic == FACTIONS_TOPIC:
		related.visible = not calm_reading
		related.text = FACTION_TOGGLE[_language][int(_faction_open)]
	elif _topic == MENTOR_TOPIC:
		related.visible = not _chapter_open
		related.text = RESPONSE_TOGGLE[_language][int(_mentor_responses)]
	elif _topic == RAIN_TOPIC:
		related.text = HIST02_TOGGLE[_language][int(_hist02_briefing)]
		if _hist02_briefing:
			_panel.get_node("Note").text = HIST02_NOTE[_language]
	elif _topic == RACK_TOPIC:
		related.text = IMU_TOGGLE[_language][int(_imu_article)] if _dmi_article else BENCH_TOGGLE[_language][int(_bench_article)]
	elif _topic == COVERAGE_TOPIC:
		related.text = LIDAR_BUTTON[_language][int(_lidar_article)]
		if _lidar_article:
			_panel.get_node("Note").text = LIDAR_NOTE[_language]
	elif _topic == HELENA_TOPIC:
		related.text = GNSS_BASE_BUTTON[_language][int(_gnss_base)]
		if _gnss_base:
			_panel.get_node("Note").text = DIFFERENTIAL_NOTE[_language] if _differential_page > 0 else GNSS_BASE.data.shared_rule.notes[NEWS_LANGUAGES[_language]]
	elif _topic == TIMING_TOPIC:
		related.text = DRIFT_BUTTON[_language][int(_drift_article)]
		if _navigation_map_article:
			related.text = NAV_START_BUTTON[_language][int(_navigation_start_article)]
	elif _topic == ORLA_TOPIC:
		related.text = LOCAL_RADIO_TOGGLE[_language][int(_local_radio_open)]
	elif _topic == NEWS_TOPIC:
		related.text = DISPATCH_TEXT[_language][int(_dispatch_archive)]
		if _dispatch_archive:
			_panel.get_node("Note").text = DISPATCH_TEXT[_language][5]
	if _topic == HELENA_TOPIC and _helena_archive:
		_panel.get_node("Note").text = HELENA_NOTE[_language]
	if _topic == RACK_TOPIC:
		_panel.get_node("Note").text = BENCH_NOTE[_language] if _bench_article else (DMI_NOTE[_language] if _dmi_article else RACK_NOTE[_language])
		if _dmi_article and _imu_article:
			_panel.get_node("Note").text = IMU_NOTE[_language]
		elif _dmi_article and _dmi_numeric_page > 0:
			_panel.get_node("Note").text = DMI_NUMERIC_NOTE[_language]
	if _topic == SIDEWALK_TOPIC:
		related.show()
		related.text = RMSE_TOGGLE[_language][int(_rmse_article)]
		if _rmse_article:
			_panel.get_node("Note").text = RMSE_NOTE[_language]
	if _topic == HIST03_VOICES_TOPIC:
		related.show()
		related.text = HIST03_SUMMARY_TOGGLE[_language][int(_hist03_summary)]
		_panel.get_node("Note").text = HIST03_NOTE[_language]
	if _topic == PARK_SPRINT_TOPIC:
		related.show()
		related.text = PARK_PHOTO_LABELS[_language][int(_park_photo_open)]
		if _park_photo_open:
			_panel.get_node("Note").text = PARK_PHOTO_LABELS[_language][13]
	var calm_button: Button = _panel.get_node("CalmPolicyReference")
	calm_button.visible = _topic == FACTIONS_TOPIC and not faction_reading
	calm_button.text = CALM_TOGGLE[_language][int(_calm_policy_open)]
	if _topic == EXPOSURE_TOPIC and _city_lens_article:
		calm_button.show()
		calm_button.text = CITY_CLEAN_TOGGLE[_language][int(_city_clean_article)]
	if _topic == LIDAR_PREVIEW_TOPIC and _octree_article:
		calm_button.show()
		calm_button.text = L6_CLOCK_TOGGLE[_language][int(_l6_clock_article)]
	if _topic == RACK_TOPIC and _dmi_article and not _imu_article:
		calm_button.show()
		calm_button.text = DMI_NUMERIC_BUTTON[_language][_dmi_numeric_page]
	if _topic == FLEET_TOPIC and _van_rig_article and _pickup_rig_article:
		calm_button.show()
		calm_button.text = KOMBI_BUTTON[_language][int(_kombi_rig_article)]
	var chapter_button: Button = _panel.get_node("ChapterRecording")
	chapter_button.visible = _topic == MENTOR_TOPIC and not _mentor_responses
	chapter_button.text = CHAPTER_TOGGLE[_language][int(_chapter_open)]
	var forecast: Button = _panel.get_node("Forecast")
	var result: Label = _panel.get_node("ForecastResult")
	if _topic == FLEET_TOPIC:
		forecast.visible = _van_rig_article
		forecast.text = PICKUP_RIG_BUTTON[_language][int(_pickup_rig_article)]
		result.hide()
		return
	if _topic == FACTIONS_TOPIC:
		forecast.visible = faction_reading
		forecast.text = "%s (%d/%d)" % [FACTION_NEXT[_language], _faction_index + 1, FACTION_IDENTITY.data.factions.size()]
		result.hide()
		return
	if _topic == MENTOR_TOPIC:
		forecast.visible = _mentor_responses or _chapter_open
		if _chapter_open:
			forecast.text = "%s (%d/%d)" % [["Next chapter", "Próximo capítulo"][_language], _chapter_mission + 1, CHAPTER_CATALOG.data.missions.size()]
		else:
			forecast.text = "%s (%d/%d)" % [RESPONSE_NEXT[_language], _mentor_mission + 1, RESPONSE_CATALOG.data.missions.size()]
		result.hide()
		return
	if _topic == PARK_SPRINT_TOPIC:
		forecast.visible = _park_photo_open
		forecast.text = "%s (%d/%d)" % [PARK_PHOTO_LABELS[_language][2], _park_photo_case + 1,
			PARK_PHOTO.data.city_review.size()]
		result.hide()
		return
	if _topic == SIDEWALK_TOPIC and _rmse_article:
		forecast.hide()
		result.hide()
		return
	if _topic == RAIN_TOPIC and _hist02_briefing:
		forecast.hide()
		result.hide()
		return
	var practice := _topic == PARALLAX_TOPIC
	var sidewalk := _topic == SIDEWALK_TOPIC
	if _topic == COVERAGE_TOPIC:
		forecast.visible = not _lidar_article and not _lidar_material_article
		forecast.text = RETURNS_BUTTON[_language][int(_lidar_returns)]
		if _lidar_returns:
			_panel.get_node("Note").text = LIDAR_MATERIAL_NOTE[_language] if _lidar_material_article else RETURNS_NOTE[_language]
		result.hide()
		return
	if _topic == RACK_TOPIC:
		forecast.visible = not _bench_article
		forecast.text = DMI_TOGGLE[_language][int(_dmi_article)]
		result.hide()
		return
	if _topic == TIMING_TOPIC:
		forecast.visible = true
		forecast.text = NAV_MAP_BUTTON[_language][int(_navigation_map_article)] if _drift_article \
			else TIMING_BUTTON[_language][int(_timing_article)]
		result.hide()
		return
	if _topic == HELENA_TOPIC:
		forecast.visible = not _gnss_base
		forecast.text = HELENA_BUTTON[_language][int(_helena_archive)]
		result.hide()
		return
	if _topic == ORLA_TOPIC:
		forecast.visible = true
		if _local_radio_open:
			forecast.text = "%s (%d/%d)" % [LOCAL_RADIO_NEXT[_language], _local_radio_station + 1, LOCAL_RADIO.data.stations.size()]
		else:
			forecast.text = "%s (%d/%d)" % [ORLA_NEXT[_language], _orla_program + 1, ORLA.data.programs.size()]
		result.hide()
		return
	if _topic == NEWS_TOPIC:
		forecast.visible = not _dispatch_archive
		forecast.text = "%s (%d/%d)" % [NEWS_NEXT[_language], _news_bulletin + 1, NEWS.data.bulletins.size()]
		result.hide()
		return
	if _topic == CITY_DETOUR_TOPIC:
		forecast.visible = true
		forecast.text = CITY_TEXT[_language][0]
		result.visible = _city_step >= 0
		if result.visible:
			result.text = _city_detour_result()
		return
	forecast.visible = _topic == RAIN_TOPIC or practice or sidewalk
	var step := _parallax_step if practice else (_sidewalk_step if sidewalk else _forecast_step)
	result.visible = forecast.visible and step >= 0
	var practice_text: Array = PARALLAX_TEXT[_language] if practice else (SIDEWALK_TEXT[_language] if sidewalk else LESSON_TEXT[_language])
	forecast.text = practice_text[0]
	if sidewalk and result.visible:
		var outcome := Sidewalk.evaluate(SIDEWALK_REFS, SIDEWALK_CASES[step], SIDEWALK_PAIRS)
		var error := "%.3f" % outcome.relative_rmse_m
		if _language == 1:
			error = error.replace(".", ",")
		var limit_text: String = practice_text[4] if outcome.state == "passed" else practice_text[5]
		result.text = "%s %s" % [practice_text[step + 1], practice_text[3] % [error, limit_text]]
	elif practice and result.visible:
		var solved := Inventory.reconstruct(PRACTICE_VIEWS.slice(0, _parallax_step + 1))
		result.text = PARALLAX_TEXT[_language][_parallax_step + 1] % solved.points.size()
	elif result.visible:
		var sample: int = LESSON_SAMPLES[_forecast_step]
		var clock := _clock_label(sample)
		var index := 1
		if sample > LESSON_EXPIRY:
			index = 5
		elif sample == LESSON_EXPIRY:
			index = 4
		elif sample == LESSON_DUE:
			index = 3
		elif Rain.starts_rain({
				"mission": "HIST-02", "active": true, "already_raining": false,
				"accepted_game_seconds": LESSON_ACCEPTED, "expiry_game_seconds": LESSON_EXPIRY,
				"current_game_seconds": sample,
		}):
			index = 2
		result.text = LESSON_TEXT[_language][index] % clock


# The colors are exact original fictional swatches; no new faction symbol is invented.
func _show_faction_palette(emblem: Dictionary) -> void:
	if _palette == null:
		_palette = HBoxContainer.new()
		_palette.name = "FactionPalette"
		_palette.add_theme_constant_override("separation", 8)
		for index in 2:
			var swatch := ColorRect.new()
			swatch.name = "Primary" if index == 0 else "Secondary"
			swatch.custom_minimum_size = Vector2(100, 26)
			swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_palette.add_child(swatch)
		_panel.add_child(_palette)
		_panel.move_child(_palette, _panel.get_node("Example").get_index() + 1)
	_palette.get_node("Primary").color = Color(emblem.primary_hex)
	_palette.get_node("Secondary").color = Color(emblem.secondary_hex)
	_palette.show()


static func _park_benches(ids: Array) -> String:
	var labels := PackedStringArray()
	for id: String in ids:
		labels.append(id.right(2))
	return ", ".join(labels)


func _park_percentage(ratio: float) -> String:
	var value := ratio * 100.0
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	var text := "%.1f" % value
	return text.replace(".", ",") if _language == 1 else text


func _park_photo_example() -> String:
	var fixture: Dictionary = PARK_PHOTO.data
	var texts: Array = PARK_PHOTO_LABELS[_language]
	var review: Dictionary = fixture.city_review[_park_photo_case]
	var required: Array = []
	for offer: Dictionary in fixture.offers:
		if offer.seed == fixture.review_offer_seed:
			required = offer.target_ids
			break
	var missing: Array = []
	for id: String in required:
		if id not in review.covered_ids:
			missing.append(id)
	var rows := PackedStringArray([texts[4] % [_park_benches(required), _park_benches(review.covered_ids)],
		texts[5] % [_park_percentage(review.area_fraction), _park_percentage(review.valid_fraction),
			texts[6 if review.approved else 7]]])
	if not missing.is_empty():
		rows.append(texts[8] % _park_benches(missing))
	if review.area_fraction < 0.85:
		rows.append(texts[9].replace("%%", "%"))
	if review.valid_fraction < 0.80:
		rows.append(texts[10].replace("%%", "%"))
	if not review.redacted:
		rows.append(texts[11])
	if not review.valid_format:
		rows.append(texts[12])
	return "\n".join(rows)


func _city_detour_result() -> String:
	var cases: Dictionary = Detours.CASES.data
	var words: Array = CITY_TEXT[_language]
	if _city_step < CITY_ROUTE_ROWS.size():
		var choice: Dictionary = cases.route_cases[CITY_ROUTE_ROWS[_city_step]]
		var route := Detours.candidate(cases.directed_segments, choice)
		if _city_step == 0 and not route.is_empty():
			return words[1] % int(route.duration_s)
		if _city_step > 0 and route.is_empty():
			return words[_city_step + 1]
	elif _city_step == CITY_ROUTE_ROWS.size():
		var overlap: Dictionary = cases.timing_cases[2]
		var elapsed := float(overlap.elapsed_s)
		var release := Detours.CAP_SECONDS
		if Detours.after(overlap.events, elapsed).closures.size() == 1 and \
				Detours.after(overlap.events, release).closures.is_empty():
			return words[4] % [int(elapsed), int(release)]
	else:
		var example := Detours.lifecycle_example()
		if not example.is_empty():
			var rate := "%.3f" % example.clutter
			if _language == 1:
				rate = rate.replace(".", ",")
			return words[5] % [int(example.calm_s), int(example.end_s), rate]
	return "Example unavailable" if _language == 0 else "Exemplo indisponível"


func _fleet_catalog_lines() -> String:
	var catalog: Dictionary = FLEET_CATALOG.data
	var lines := PackedStringArray()
	for i in FLEET_GROUPS.size():
		var kind: String = FLEET_GROUPS[i]
		var entries := PackedStringArray()
		for item: Dictionary in catalog.entries:
			if item.kind != kind:
				continue
			var title: String = FLEET_ITEM_NAMES[item.id][_language]
			var status := ("default" if _language == 0 else "padrão") if item.id == catalog.defaults[kind] \
				else "%d Coords" % int(item.reference_price_coords)
			entries.append("%s (%s)" % [title, status])
		lines.append("%s: %s" % [FLEET_GROUP_NAMES[_language][i], " · ".join(entries)])
	return "\n".join(lines)


static func _clock_label(seconds: int) -> String:
	var minute := posmod(floori(seconds / 60.0), 24 * 60)
	var label := "%02d:%02d" % [floori(minute / 60.0), minute % 60]
	var remainder := posmod(seconds, 60)
	return label if remainder == 0 else label + ":%02d" % remainder


func _rack_number(value: float, pattern: String) -> String:
	var shown := pattern % value
	if _language == 1:
		shown = shown.replace(".", ",")
	return "−" + shown.substr(1) if shown.begins_with("-") else shown


func _rack_revision_text() -> Array[String]:
	var data: Dictionary = RACK_REFERENCE.data
	var initial: Dictionary = data.revisions[0]
	var moved: Dictionary = data.revisions[1]
	var first: Dictionary = data.cases[0]
	var not_yet: Dictionary = data.cases[1]
	var later: Dictionary = data.cases[3]
	var mount_a := _rack_number(initial.physical_m, "%+.2f")
	var mount_b := _rack_number(moved.physical_m, "%+.2f")
	var estimate := _rack_number(moved.estimated_m, "%+.2f")
	var before_move := _rack_number(not_yet.sample_s, "%.3f")
	var difference := _rack_number(later.expected_abs_error_m, "%.2f")
	if _language == 0:
		return ["Camera mount history",
			"At %d s, slot A has a %s m lever arm on body X, not map East." % [initial.effective_s, mount_a],
			"The %d s capture keeps slot A’s revision. Slot B has no mount at %s s. From %d s, its physical value is %s m but the stale estimate is %s m. At %d s, their %s m difference is not survey RMSE." % [
				first.sample_s, before_move, moved.effective_s, mount_b, estimate, later.sample_s, difference]]
	return ["Histórico da montagem da câmera",
		"Aos %d s, o suporte A tem braço de alavanca de %s m no eixo X do veículo, não no Leste do mapa." % [initial.effective_s, mount_a],
		"A captura aos %d s mantém a revisão do suporte A. O suporte B não tem montagem aos %s s. A partir de %d s, o valor físico é %s m, mas a estimativa antiga é %s m. Aos %d s, a diferença de %s m não é o RMSE do levantamento." % [
			first.sample_s, before_move, moved.effective_s, mount_b, estimate, later.sample_s, difference]]


func _advance_differential_example() -> void:
	if _topic != HELENA_TOPIC or not _gnss_base:
		return
	_differential_page = posmod(_differential_page + 1, 5)
	_present()


func _differential_example() -> Array[String]:
	if _differential_page == 1:
		var ordinary := DIFFERENTIAL.rental(DGNSS_RENTAL.data.rental_cases[0])
		var calm49 := DIFFERENTIAL.rental(DGNSS_RENTAL.data.rental_cases[4])
		var calm50 := DIFFERENTIAL.rental(DGNSS_RENTAL.data.rental_cases[5])
		var c: Dictionary = DGNSS_RENTAL.data.correction_example
		var delta := DIFFERENTIAL.base_correction(c.known_position_enu, c.measured_position_enu)
		var east := _rack_number(delta[0], "%+.2f")
		var north := _rack_number(delta[1], "%+.2f")
		var up := _rack_number(delta[2], "%+.2f")
		if _language == 0:
			return ["DGNSS · base rental and recording",
				"Normal fee: %d Coords. Optional Calm subsidy: balance 49 pays %d; balance 50 pays %d." % [ordinary.effective_fee_coords, calm49.effective_fee_coords, calm50.effective_fee_coords],
				"Renting and recording require separate checks. Base openness 0.8 meets the minimum. Known minus measured ENU gives (%s, %s, %s) m; missing observations remain missing." % [east, north, up]]
		return ["DGNSS · aluguel e registro da base",
			"Preço normal: %d Coords. Subsídio opcional no modo Calmo: saldo 49 paga %d; saldo 50 paga %d." % [ordinary.effective_fee_coords, calm49.effective_fee_coords, calm50.effective_fee_coords],
			"Aluguel e registro têm verificações distintas. Abertura de céu 0,8 atende ao mínimo. ENU conhecido menos medido dá (%s, %s, %s) m; observações ausentes continuam ausentes." % [east, north, up]]
	if _differential_page == 2:
		var mark: Dictionary = DGNSS_ROVER.data.prepared_mark
		var gate := DIFFERENTIAL.rover_gate(mark, mark.mark_id, DGNSS_ROVER.data.cases[1])
		var sigma := _rack_number(gate.residual_sigma_m, "%.2f")
		if _language == 0:
			return ["DGNSS · rover range and fallback",
				"3 km East, 4 km North: %d m horizontal baseline; modeled residual sigma %s m." % [gate.baseline_m, sigma],
				"Exactly 10 km is eligible; farther is not. A missing base correction prevents differential correction even inside range. The original observation is retained on fallback; local multipath remains."]
		return ["DGNSS · alcance e retorno do rover",
			"3 km Leste, 4 km Norte: linha de base horizontal de %d m; sigma residual modelado de %s m." % [gate.baseline_m, sigma],
			"Exatamente 10 km é elegível; acima disso, não. Se falta correção da base, não há correção diferencial mesmo dentro do alcance. A observação original é preservada; o multipath local permanece."]
	if _differential_page == 4:
		var agree := DIFFERENTIAL.control_gate(PPK_CONTROL.data.cases[6])
		var disagree := DIFFERENTIAL.control_gate(PPK_CONTROL.data.cases[5])
		var a := _rack_number(agree.mahalanobis_distance, "%.3f")
		var b := _rack_number(disagree.mahalanobis_distance, "%.3f")
		if _language == 0:
			return ["PPK · independent controls and checks",
				"E/N covariance +0.8 m², unit variances: (2, 2, 0) m gives D %s; (2, −2, 0) m gives D %s." % [a, b],
				"The second fails. Reject if any axis exceeds 3 sigma OR joint D exceeds 3.76. Independent CQ checkpoints never enter the adjustment."]
		return ["PPK · controles e checagens independentes",
			"Covariância E/N +0,8 m², variâncias unitárias: (2, 2, 0) m dá D %s; (2, −2, 0) m dá D %s." % [a, b],
			"O segundo falha. Rejeita se qualquer eixo excede 3 sigmas OU D conjunto excede 3,76. Checkpoints independentes não entram no ajuste."]
	var code: float = DIFFERENTIAL.ppk_sigma(PPK_PREFLIGHT.data.sigma_cases[0])
	var phase: float = DIFFERENTIAL.ppk_sigma(PPK_PREFLIGHT.data.sigma_cases[1])
	var code_text := _rack_number(code, "%.5f")
	var phase_text := _rack_number(phase, "%.5f")
	if _language == 0:
		return ["PPK · log preflight and modeled sigma",
			"At 5 km and openness 0.8: code sigma %s m; phase sigma %s m." % [code_text, phase_text],
			"PPK needs a base log and at least one eligible matched epoch. The base log must cover the available rover span to within 2 s; longer logs are fine. Missing logs keep the original forward trajectory. These are model terms, not measured accuracy."]
	return ["PPK · verificação do log e sigma modelado",
		"A 5 km e abertura 0,8: sigma de código %s m; de fase %s m." % [code_text, phase_text],
		"PPK requer log da base e ao menos uma época elegível com correção. O log da base deve cobrir o intervalo disponível do rover a até 2 s; logs mais longos servem. Sem log, mantém-se a trajetória original. São termos do modelo, não acurácia medida."]


func _forecast_advance() -> void:
	if _topic == FLEET_TOPIC and _van_rig_article:
		_pickup_rig_article = not _pickup_rig_article
		_kombi_rig_article = false
		_present()
		return
	if _topic == FACTIONS_TOPIC and _faction_open:
		_faction_index = posmod(_faction_index + 1, FACTION_IDENTITY.data.factions.size())
		_present()
		return
	if _topic == PARK_SPRINT_TOPIC and _park_photo_open:
		_park_photo_case = posmod(_park_photo_case + 1, PARK_PHOTO.data.city_review.size())
		_present()
		return
	if _topic == COVERAGE_TOPIC and not _lidar_article:
		_lidar_returns = not _lidar_returns
		_present()
		return
	if _topic == RACK_TOPIC:
		if _bench_article:
			return
		_dmi_article = not _dmi_article
		_dmi_numeric_page = 0
		_imu_article = false
		_present()
		return

	if _topic == PARALLAX_TOPIC:
		_parallax_step = posmod(_parallax_step + 1, PRACTICE_VIEWS.size())
	elif _topic == SIDEWALK_TOPIC:
		_sidewalk_step = posmod(_sidewalk_step + 1, SIDEWALK_CASES.size())
	elif _topic == RAIN_TOPIC:
		_forecast_step = posmod(_forecast_step + 1, LESSON_SAMPLES.size())
	elif _topic == CITY_DETOUR_TOPIC:
		_city_step = posmod(_city_step + 1, CITY_ROUTE_ROWS.size() + 2)
	elif _topic == MENTOR_TOPIC and _chapter_open:
		_chapter_mission = posmod(_chapter_mission + 1, CHAPTER_CATALOG.data.missions.size())
	elif _topic == MENTOR_TOPIC and _mentor_responses:
		_mentor_mission = posmod(_mentor_mission + 1, RESPONSE_CATALOG.data.missions.size())
	elif _topic == NEWS_TOPIC:
		_news_bulletin = posmod(_news_bulletin + 1, NEWS.data.bulletins.size())
	elif _topic == TIMING_TOPIC:
		if _drift_article:
			_navigation_map_article = not _navigation_map_article
			_navigation_start_article = false
		else:
			_timing_article = not _timing_article
	elif _topic == HELENA_TOPIC:
		_helena_archive = not _helena_archive
	elif _topic == ORLA_TOPIC:
		if _local_radio_open:
			_local_radio_station = posmod(_local_radio_station + 1, LOCAL_RADIO.data.stations.size())
		else:
			_orla_program = posmod(_orla_program + 1, ORLA.data.programs.size())
	_present()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		get_viewport().set_input_as_handled()
		_open_glossary()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(STORY)
