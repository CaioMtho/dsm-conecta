-- Seed idempotente de conteúdo institucional oficial do curso DSM — FATEC Zona Sul.
-- Todos os registros utilizam UUIDs determinísticos (prefixo 59000000-0000-4000-8000-*)
-- e cláusulas ON CONFLICT DO NOTHING, permitindo reexecuções seguras sem duplicação.

INSERT INTO course_info (
    id, slug, title, summary, graduate_profile, duration_semesters,
    shifts, admission_forms, status, created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000101',
        'dsm-fatec-zona-sul',
        'Tecnologia em Desenvolvimento de Software Multiplataforma',
        'O Curso Superior de Tecnologia em Desenvolvimento de Software Multiplataforma (DSM) da FATEC Zona Sul (Dom Paulo Evaristo Arns) é público, gratuito e mantido pelo Centro Paula Souza. Formação prática orientada a projetos integradores semestrais, abrangendo aplicações web, dispositivos móveis, computação em nuvem, Internet das Coisas, ciência de dados e inteligência artificial.',
        'O tecnólogo em Desenvolvimento de Software Multiplataforma projeta, desenvolve, testa e implanta soluções de software para múltiplas plataformas (Web, Mobile e Desktop), integrando bancos de dados relacionais e não relacionais, APIs distribuídas, serviços em nuvem, práticas de DevOps/CI-CD, segurança da informação, UX e aprendizado de máquina com responsabilidade ética e social.',
        6,
        '["Matutino", "Noturno"]'::jsonb,
        '["Vestibular FATEC", "Provão Paulista Seriado", "Transferência e Reingresso"]'::jsonb,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT DO NOTHING;

INSERT INTO curriculum_subjects (
    id, code, name, semester, workload_hours, description,
    status, created_by, approved_by, approved_at
)
VALUES
    -- 1º Semestre
    (
        '59000000-0000-4000-8000-000000000201',
        'DSM-101',
        'Algoritmos e Lógica de Programação',
        1,
        80,
        'Fundamentos do pensamento computacional, tipos de dados, estruturas condicionais, laços de repetição, modularização e resolução estruturada de problemas.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000202',
        'DSM-102',
        'Desenvolvimento Web I',
        1,
        80,
        'Construção de interfaces web semânticas e responsivas com HTML5, CSS3, acessibilidade básica e introdução ao JavaScript no navegador.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000203',
        'DSM-103',
        'Design Digital',
        1,
        80,
        'Princípios de comunicação visual, tipografia, teoria das cores, prototipação de interfaces digitais e sistemas de design para aplicações interativas.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000204',
        'DSM-104',
        'Engenharia de Software I',
        1,
        80,
        'Ciclo de vida de software, levantamento e especificação de requisitos, processos de desenvolvimento, versionamento de código e boas práticas colaborativas.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000205',
        'DSM-105',
        'Modelagem de Banco de Dados',
        1,
        80,
        'Modelos conceitual, lógico e físico de dados, diagramas entidade-relacionamento, normalização e integridade referencial.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000206',
        'DSM-106',
        'Sistemas Operacionais e Redes de Computadores',
        1,
        80,
        'Arquitetura de sistemas operacionais, processos, memória, sistema de arquivos, protocolos TCP/IP, HTTP, DNS e fundamentos de redes locais e internet.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    -- 2º Semestre
    (
        '59000000-0000-4000-8000-000000000207',
        'DSM-201',
        'Banco de Dados Relacional',
        2,
        80,
        'Linguagem SQL (DDL, DML, DQL e DCL), consultas complexas, junções, visões, índices, transações ACID, procedimentos armazenados e gatilhos.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000208',
        'DSM-202',
        'Desenvolvimento Web II',
        2,
        80,
        'Desenvolvimento back-end para web, arquitetura MVC, construção de APIs REST, autenticação, sessões e integração com bancos relacionais.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000209',
        'DSM-203',
        'Engenharia de Software II',
        2,
        80,
        'Análise e projeto orientado a objetos, modelagem UML, padrões arquiteturais, métricas de qualidade e gerenciamento de configuração.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000210',
        'DSM-204',
        'Estrutura de Dados',
        2,
        80,
        'Listas, pilhas, filas, árvores, tabelas hash, grafos, algoritmos de busca e ordenação e análise de complexidade assintótica.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000211',
        'DSM-205',
        'Matemática para Computação',
        2,
        80,
        'Lógica proposicional e de predicados, teoria dos conjuntos, funções, relações, combinatória e grafos aplicados à computação.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000212',
        'DSM-206',
        'Técnicas de Programação I',
        2,
        80,
        'Paradigma de programação orientada a objetos, encapsulamento, herança, polimorfismo, tratamento de exceções e boas práticas de código limpo.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    -- 3º Semestre
    (
        '59000000-0000-4000-8000-000000000213',
        'DSM-301',
        'Álgebra Linear',
        3,
        80,
        'Vetores, matrizes, sistemas lineares, espaços vetoriais e transformações lineares aplicadas à computação gráfica e ciência de dados.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000214',
        'DSM-302',
        'Banco de Dados Não Relacional',
        3,
        80,
        'Bancos orientados a documentos, chave-valor, colunares, grafos e séries temporais; modelagem orientada a consultas e escalabilidade horizontal.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000215',
        'DSM-303',
        'Desenvolvimento Web III',
        3,
        80,
        'Aplicações web modernas baseadas em componentes, gerenciamento de estado, consumo assíncrono de APIs, WebSockets e otimização de performance.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000216',
        'DSM-304',
        'Gestão Ágil de Projetos de Software',
        3,
        80,
        'Frameworks ágeis (Scrum e Kanban), planejamento iterativo, priorização de backlog, métricas de fluxo e gestão colaborativa de equipes.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000217',
        'DSM-305',
        'Interação Humano Computador',
        3,
        40,
        'Heurísticas de usabilidade, acessibilidade digital (WCAG), arquitetura da informação e avaliação de interfaces centradas no usuário.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000218',
        'DSM-306',
        'Técnicas de Programação II',
        3,
        80,
        'Padrões de projeto (Design Patterns), princípios SOLID, programação assíncrona, concorrência e injeção de dependências.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000219',
        'DSM-307',
        'Inglês I',
        3,
        40,
        'Compreensão e produção em língua inglesa aplicadas à leitura de documentações técnicas e comunicação inicial em ambientes de TI.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    -- 4º Semestre
    (
        '59000000-0000-4000-8000-000000000220',
        'DSM-401',
        'Estatística Aplicada',
        4,
        80,
        'Estatística descritiva, probabilidade, distribuições, inferência estatística, correlação e análise exploratória de dados.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000221',
        'DSM-402',
        'Experiência do Usuário',
        4,
        40,
        'Pesquisa com usuários, jornadas, testes de usabilidade, prototipação interativa e design inclusivo para produtos multiplataforma.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000222',
        'DSM-403',
        'Integração e Entrega Contínua',
        4,
        80,
        'Pipelines automatizados de build, testes e deploy (CI/CD), conteinerização com Docker, observabilidade e infraestrutura reproduzível.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000223',
        'DSM-404',
        'Internet das Coisas e Aplicações',
        4,
        80,
        'Sensores, atuadores, protocolos leves de mensageria (MQTT), computação de borda, telemetria em tempo real e integração com sistemas distribuídos.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000224',
        'DSM-405',
        'Laboratório de Desenvolvimento Web',
        4,
        80,
        'Projeto integrador full-stack voltado à construção, validação e publicação de aplicação web completa em equipe multidisciplinar.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000225',
        'DSM-406',
        'Programação para Dispositivos Móveis I',
        4,
        80,
        'Arquitetura de aplicativos móveis, ciclos de vida, navegação, armazenamento local offline e consumo de serviços REST.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000226',
        'DSM-407',
        'Inglês II',
        4,
        40,
        'Comunicação técnica intermediária em inglês, interpretação de especificações, issues e discussões de engenharia de software.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    -- 5º Semestre
    (
        '59000000-0000-4000-8000-000000000227',
        'DSM-501',
        'Aprendizagem de Máquina',
        5,
        80,
        'Algoritmos supervisionados e não supervisionados, pré-processamento de dados, validação cruzada e avaliação de modelos preditivos.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000228',
        'DSM-502',
        'Computação em Nuvem I',
        5,
        80,
        'Modelos de serviço em nuvem (IaaS, PaaS, SaaS), provisionamento de máquinas virtuais, redes virtuais, armazenamento e segurança básica.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000229',
        'DSM-503',
        'Fundamentos da Redação Técnica',
        5,
        40,
        'Elaboração de documentos de arquitetura, relatórios técnicos, manuais de operação, artigos científicos e apresentações estruturadas.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000230',
        'DSM-504',
        'Laboratório de Desenvolvimento para Dispositivos Móveis',
        5,
        80,
        'Projeto integrador dedicado à entrega de aplicativo móvel conectado a back-end em nuvem com sensores, autenticação e persistência local.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000231',
        'DSM-505',
        'Programação para Dispositivos Móveis II',
        5,
        80,
        'Recursos nativos (GPS, câmera, sensores), sincronização offline-first, notificações, testes automatizados e empacotamento para lojas.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000232',
        'DSM-506',
        'Segurança no Desenvolvimento de Aplicações',
        5,
        80,
        'OWASP Top 10, criptografia aplicada, HTTPS/TLS, controle de acesso baseado em papéis (RBAC), auditoria e conformidade com a LGPD.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000233',
        'DSM-507',
        'Inglês III',
        5,
        40,
        'Apresentações técnicas, escrita de documentação de APIs e interação profissional em inglês em projetos de tecnologia.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    -- 6º Semestre
    (
        '59000000-0000-4000-8000-000000000234',
        'DSM-601',
        'Computação em Nuvem II',
        6,
        80,
        'Arquiteturas distribuídas escaláveis, balanceamento de carga, tolerância a falhas, mensageria em produção, custos e automação em nuvem.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000235',
        'DSM-602',
        'Ética Profissional e Patente',
        6,
        40,
        'Propriedade intelectual, licenças de software livre e dados abertos, ética em inteligência artificial, privacidade e responsabilidade social.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000236',
        'DSM-603',
        'Laboratório de Desenvolvimento Multiplataforma',
        6,
        80,
        'Projeto integrador final combinando cliente Android, Web e Desktop, back-end distribuído, telemetria em tempo real, ensaio de carga e ação social.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000237',
        'DSM-604',
        'Mineração de Dados',
        6,
        80,
        'Extração de conhecimento em grandes volumes de dados, detecção de anomalias, agrupamento, séries temporais e visualização analítica.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000238',
        'DSM-605',
        'Processamento de Linguagem Natural',
        6,
        80,
        'Representação de texto, análise de sentimentos, classificação documental, modelos de linguagem e aplicações práticas em português.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000239',
        'DSM-606',
        'Qualidade e Testes de Software',
        6,
        80,
        'Desenvolvimento orientado a testes (TDD), testes unitários, integração, acessibilidade, carga e automação da garantia de qualidade.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000240',
        'DSM-607',
        'Inglês IV',
        6,
        40,
        'Comunicação profissional avançada em inglês para entrevistas técnicas, defesa de projetos e colaboração em equipes internacionais.',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT DO NOTHING;

INSERT INTO projects (
    id, title, summary, description, image_url, technologies,
    semester_label, authors, repository_url, status,
    created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000301',
        'DSM Conecta',
        'Plataforma multiplataforma de divulgação institucional do curso DSM com telemetria IoT/MQTT e análise em tempo real.',
        'Sistema completo composto por aplicativo Flutter (Android, Web e Desktop) com suporte offline-first e conformidade LGPD, broker Mosquitto autenticado, serviço assíncrono de ingestão em TimescaleDB, API Gateway FastAPI com WebSocket em tempo real e painel público de dados abertos.',
        NULL,
        '["Flutter", "FastAPI", "TimescaleDB", "MQTT", "Docker"]'::jsonb,
        '6º Semestre',
        '["Equipe DSM Conecta — FATEC Zona Sul"]'::jsonb,
        'https://github.com/CaioMtho/dsm-conecta',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000302',
        'AgroSense IoT',
        'Monitoramento inteligente de umidade, temperatura e irrigação para hortas comunitárias da Zona Sul.',
        'Solução de Internet das Coisas com microcontroladores ESP32 publicando leituras via MQTT em séries temporais, com alertas automáticos de irrigação e painel web responsivo para voluntários das hortas urbanas.',
        NULL,
        '["ESP32", "MQTT", "Python", "React", "PostgreSQL"]'::jsonb,
        '4º Semestre',
        '["Turma DSM 4º Semestre"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000303',
        'Rota Acessível SP',
        'Mapa colaborativo de acessibilidade urbana no entorno de estações e equipamentos públicos.',
        'Aplicativo móvel e API geoespacial que permite a cidadãos mapear rampas, pisos táteis e obstáculos em calçadas, apoiando deslocamentos acessíveis na região do Jardim São Luís e Santo Amaro.',
        NULL,
        '["Flutter", "TypeScript", "Node.js", "MongoDB", "Docker"]'::jsonb,
        '5º Semestre',
        '["Grupo Inclusão Digital DSM"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000304',
        'MedAgenda Comunitária',
        'Sistema web de apoio ao agendamento e acompanhamento de campanhas preventivas de saúde.',
        'Projeto integrador desenvolvido para reduzir filas e facilitar o lembrete de vacinação e consultas em unidades básicas de saúde, com foco em usabilidade para público com baixa familiaridade digital.',
        NULL,
        '["React", "Node.js", "PostgreSQL", "TypeScript"]'::jsonb,
        '3º Semestre',
        '["Squad Saúde Digital DSM"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000305',
        'ReciclaSul',
        'Portal de conexão entre pontos de entrega voluntária, moradores e cooperativas de reciclagem.',
        'Plataforma web responsiva com catálogo de materiais recicláveis, agenda de coleta seletiva por bairro e indicadores de resíduos desviados de aterros sanitários.',
        NULL,
        '["JavaScript", "Node.js", "PostgreSQL", "HTML5", "CSS3"]'::jsonb,
        '2º Semestre',
        '["Coletivo Sustentável DSM"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000306',
        'DataCampus Analytics',
        'Painel analítico de indicadores abertos de permanência e engajamento em atividades acadêmicas.',
        'Ferramenta de mineração de dados e visualização de séries temporais construída com Python, FastAPI e aprendizado de máquina para apoiar programas de monitoria estudantil preservando anonimato.',
        NULL,
        '["Python", "FastAPI", "Scikit-Learn", "TimescaleDB"]'::jsonb,
        '6º Semestre',
        '["Núcleo de Dados DSM"]'::jsonb,
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO testimonials (
    id, author_name, author_role, graduation_year, quote, photo_url,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000401',
        'Beatriz Almeida',
        'egresso',
        2025,
        'Entrei na FATEC Zona Sul sem experiência prévia em programação e saí atuando como engenheira de software full-stack. Os projetos integradores de cada semestre simulam exatamente os desafios do mercado.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000402',
        'Rafael Costa',
        'egresso',
        2024,
        'A combinação de desenvolvimento mobile, nuvem, bancos de dados e testes automatizados me deu base sólida para conquistar minha primeira vaga ainda no quarto semestre.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000403',
        'Camila Nogueira',
        'egresso',
        2025,
        'Ter um ensino superior público, gratuito e com professores próximos dos estudantes transformou minha trajetória profissional na área de dados e APIs.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000404',
        'Gabriel Henrique',
        'estudante',
        NULL,
        'O que mais gosto no curso de DSM é colocar a mão na massa desde o primeiro semestre: trabalhamos com Git, Docker, metodologias ágeis e entrega contínua em equipe.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000405',
        'Larissa Fernandes',
        'estudante',
        NULL,
        'Na disciplina de IoT e no Laboratório Multiplataforma consegui unir interface acessível, sensores e visualização em tempo real em um projeto com impacto real para a comunidade.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000406',
        'Thiago Oliveira',
        'estudante',
        NULL,
        'O turno noturno me permite trabalhar durante o dia e estudar com qualidade perto de casa, construindo um portfólio real no GitHub a cada semestre.',
        NULL,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO events (
    id, title, description, event_type, location_name,
    latitude, longitude, starts_at, ends_at, qr_token,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000501',
        'Mostra Tecnológica DSM Conecta — FATEC Zona Sul',
        'Apresentação ao vivo dos projetos multiplataforma desenvolvidos pelos estudantes de DSM, demonstração do questionário vocacional e visita guiada aos laboratórios da FATEC Zona Sul.',
        'feira',
        'Campus FATEC Zona Sul — Rua Frederico Grotte, 322, Jardim São Luís, São Paulo - SP',
        -23.6494,
        -46.7327,
        now() - INTERVAL '2 hours',
        now() + INTERVAL '30 days',
        'dsm-fatec-zs-mostra-conecta-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000502',
        'Vestibular FATEC — Inscrições e Orientações para DSM',
        'Período de divulgação das inscrições, isenção/redução de taxa e cronograma oficial do processo seletivo do Centro Paula Souza para ingresso no curso de DSM.',
        'vestibular',
        'Portal Oficial Vestibular FATEC (vestibularfatec.com.br) e Secretaria FATEC Zona Sul',
        -23.6494,
        -46.7327,
        now() + INTERVAL '5 days',
        now() + INTERVAL '35 days',
        'dsm-fatec-zs-vestibular-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000503',
        'Ação de Divulgação DSM em Escolas Públicas da Zona Sul',
        'Roda de conversa com estudantes do Ensino Médio sobre carreira em tecnologia, ensino superior público gratuito na FATEC e oficina prática com o aplicativo DSM Conecta.',
        'divulgacao',
        'Escolas Estaduais Parceiras — Diretoria de Ensino Sul 2 (São Paulo - SP)',
        -23.6531,
        -46.7395,
        now() + INTERVAL '7 days',
        now() + INTERVAL '7 days' + INTERVAL '4 hours',
        'dsm-fatec-zs-acao-escolas-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000504',
        'Palestra: Arquitetura Orientada a Eventos, IoT e Dados Abertos',
        'Palestra técnica aberta à comunidade apresentando os bastidores de mensageria MQTT, bancos de séries temporais e privacidade by-design (LGPD) em aplicações multiplataforma.',
        'palestra',
        'Auditório da FATEC Zona Sul — Jardim São Luís',
        -23.6494,
        -46.7327,
        now() + INTERVAL '14 days',
        now() + INTERVAL '14 days' + INTERVAL '2 hours',
        'dsm-fatec-zs-palestra-arquitetura-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000505',
        'Apresentação Pública dos Projetos Integradores DSM',
        'Sessão aberta de demonstração dos softwares desenvolvidos pelos estudantes do 1º ao 6º semestre, com entrega de devolutiva aos parceiros comunitários.',
        'feira',
        'Laboratórios de Informática e Pátio — FATEC Zona Sul',
        -23.6494,
        -46.7327,
        now() + INTERVAL '21 days',
        now() + INTERVAL '21 days' + INTERVAL '4 hours',
        'dsm-fatec-zs-apresentacao-pi-2026',
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT DO NOTHING;

INSERT INTO faqs (
    id, question, answer, display_order,
    status, created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000601',
        'O curso de DSM na FATEC Zona Sul é realmente gratuito?',
        'Sim. A FATEC Zona Sul é uma instituição pública estadual mantida pelo Centro Paula Souza (Governo do Estado de São Paulo). Não há cobrança de matrícula nem de mensalidade durante toda a graduação.',
        1,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000602',
        'Qual é a duração do curso e quais turnos são oferecidos?',
        'O curso superior de tecnologia em DSM tem duração regular de 6 semestres (3 anos), com carga horária total de 2.800 horas. A oferta de turmas (Matutino e Noturno) é confirmada semestralmente no edital do Vestibular FATEC.',
        2,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000603',
        'Quais são as formas de ingresso no curso?',
        'O ingresso ocorre principalmente pelo Vestibular FATEC (realizado duas vezes ao ano, com pontuação acrescida para egressos de escola pública e pretos, pardos e indígenas) e pelo Provão Paulista Seriado para estudantes da rede pública.',
        3,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000604',
        'Preciso já saber programar antes de ingressar em DSM?',
        'Não é necessário conhecimento prévio em programação. O 1º semestre inicia pelos fundamentos em Algoritmos e Lógica de Programação, Desenvolvimento Web I, Design Digital e Modelagem de Banco de Dados.',
        4,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000605',
        'Como funcionam os Projetos Integradores ao longo da graduação?',
        'Em todos os semestres, os estudantes desenvolvem projetos práticos integrando os conteúdos das disciplinas daquela etapa, construindo um portfólio real com versionamento, revisão de código, testes e apresentações públicas.',
        5,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000606',
        'O curso de DSM possui certificações intermediárias?',
        'Sim. Conforme o projeto pedagógico do Centro Paula Souza, o estudante pode obter certificações intermediárias de qualificação tecnológica ao concluir ciclos específicos (como Desenvolvimento Front-end, Back-end e Multiplataforma), além do diploma de Tecnólogo ao final do 6º semestre.',
        6,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000607',
        'Em quais áreas o tecnólogo em DSM pode atuar no mercado?',
        'O egresso pode atuar como desenvolvedor front-end, back-end, mobile ou full-stack, engenheiro de software, analista de dados, especialista em DevOps/nuvem, arquiteto de soluções IoT e engenheiro de qualidade (QA).',
        7,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000608',
        'Meus dados pessoais são coletados ao usar o DSM Conecta?',
        'Não. Toda telemetria depende de consentimento explícito e granular (LGPD) e usa apenas um identificador aleatório e descartável de sessão (UUID v4). Você pode consultar seu histórico, revogar o consentimento ou excluir os dados da sessão a qualquer momento na tela de Privacidade.',
        8,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO quiz_questions (
    id, prompt, display_order, status, created_by, approved_by, approved_at
)
VALUES
    (
        '59000000-0000-4000-8000-000000000701',
        'Ao começar um novo projeto de software na faculdade, qual etapa mais desperta seu interesse?',
        1,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000702',
        'Qual disciplina da matriz curricular de DSM você teria mais curiosidade em cursar primeiro?',
        2,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000703',
        'Em uma feira tecnológica da FATEC, qual desafio você escolheria liderar no seu grupo?',
        3,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000704',
        'Quando você usa um aplicativo no dia a dia, o que mais chama sua atenção?',
        4,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000705',
        'Se um sistema apresentar lentidão durante um evento com muitos visitantes, onde você investigaria primeiro?',
        5,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000706',
        'Qual tipo de ferramenta ou tecnologia mais combina com o seu estilo de aprendizado?',
        6,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000707',
        'Em uma equipe ágil de desenvolvimento, em qual papel você se sentiria mais à vontade?',
        7,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    ),
    (
        '59000000-0000-4000-8000-000000000708',
        'Pensando no Projeto Integrador do 6º semestre, qual entrega deixaria você mais orgulhoso(a)?',
        8,
        'publicado',
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        (SELECT id FROM admin_users WHERE role = 'coordenador' ORDER BY created_at ASC LIMIT 1),
        now()
    )
ON CONFLICT (id) DO NOTHING;

-- Matriz de pesos balanceada entre os 4 perfis:
-- Cada questão soma exatamente (5, 5, 5, 5) e o total do questionário soma (40, 40, 40, 40).
INSERT INTO quiz_options (
    id, question_id, label, display_order,
    weight_frontend_mobile, weight_backend_dados, weight_infra_iot, weight_fullstack
)
VALUES
    -- Questão 1
    (
        '59000000-0000-4000-8000-000000000801',
        '59000000-0000-4000-8000-000000000701',
        'Desenhar telas acessíveis, fluxos intuitivos e animações responsivas para celular e web',
        1, 4, 0, 0, 1
    ),
    (
        '59000000-0000-4000-8000-000000000802',
        '59000000-0000-4000-8000-000000000701',
        'Modelar o banco de dados, criar APIs seguras e extrair métricas relevantes',
        2, 0, 4, 1, 0
    ),
    (
        '59000000-0000-4000-8000-000000000803',
        '59000000-0000-4000-8000-000000000701',
        'Configurar sensores, mensageria MQTT, containers Docker e automação na nuvem',
        3, 0, 1, 4, 0
    ),
    (
        '59000000-0000-4000-8000-000000000804',
        '59000000-0000-4000-8000-000000000701',
        'Conectar todas as camadas, da interface do usuário até a persistência no servidor',
        4, 1, 0, 0, 4
    ),
    -- Questão 2
    (
        '59000000-0000-4000-8000-000000000805',
        '59000000-0000-4000-8000-000000000702',
        'Experiência do Usuário (UX) e Programação para Dispositivos Móveis',
        1, 4, 1, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000806',
        '59000000-0000-4000-8000-000000000702',
        'Banco de Dados Não Relacional, Mineração de Dados e Aprendizagem de Máquina',
        2, 1, 4, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000807',
        '59000000-0000-4000-8000-000000000702',
        'Internet das Coisas (IoT), Computação em Nuvem e Integração Contínua',
        3, 0, 0, 4, 1
    ),
    (
        '59000000-0000-4000-8000-000000000808',
        '59000000-0000-4000-8000-000000000702',
        'Laboratório de Desenvolvimento Multiplataforma integrando web, mobile e APIs',
        4, 0, 0, 1, 4
    ),
    -- Questão 3
    (
        '59000000-0000-4000-8000-000000000809',
        '59000000-0000-4000-8000-000000000703',
        'Garantir que o aplicativo rode com layout impecável no celular, navegador e desktop',
        1, 4, 0, 0, 1
    ),
    (
        '59000000-0000-4000-8000-000000000810',
        '59000000-0000-4000-8000-000000000703',
        'Construir o painel de estatísticas, relatórios e exportação de dados abertos',
        2, 0, 4, 1, 0
    ),
    (
        '59000000-0000-4000-8000-000000000811',
        '59000000-0000-4000-8000-000000000703',
        'Montar sensores de presença no estande e assegurar comunicação estável em tempo real',
        3, 0, 1, 4, 0
    ),
    (
        '59000000-0000-4000-8000-000000000812',
        '59000000-0000-4000-8000-000000000703',
        'Coordenar a integração ponta a ponta entre o aplicativo, o servidor e o banco de dados',
        4, 1, 0, 0, 4
    ),
    -- Questão 4
    (
        '59000000-0000-4000-8000-000000000813',
        '59000000-0000-4000-8000-000000000704',
        'Clareza visual, contraste de cores, navegação simples e resposta imediata ao toque',
        1, 4, 1, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000814',
        '59000000-0000-4000-8000-000000000704',
        'Precisão das recomendações, rapidez nas buscas e confiabilidade das informações exibidas',
        2, 1, 4, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000815',
        '59000000-0000-4000-8000-000000000704',
        'Capacidade de funcionar offline, sincronizar sem perda de dados e suportar picos de acesso',
        3, 0, 0, 4, 1
    ),
    (
        '59000000-0000-4000-8000-000000000816',
        '59000000-0000-4000-8000-000000000704',
        'Como recursos distintos (interface, conta, histórico e notificações) trabalham em harmonia',
        4, 0, 0, 1, 4
    ),
    -- Questão 5
    (
        '59000000-0000-4000-8000-000000000817',
        '59000000-0000-4000-8000-000000000705',
        'Renderização de telas, cache local no cliente e feedback visual de carregamento',
        1, 4, 0, 0, 1
    ),
    (
        '59000000-0000-4000-8000-000000000818',
        '59000000-0000-4000-8000-000000000705',
        'Índices SQL, plano de execução de consultas e tempo de resposta dos endpoints da API',
        2, 0, 4, 1, 0
    ),
    (
        '59000000-0000-4000-8000-000000000819',
        '59000000-0000-4000-8000-000000000705',
        'Limites de conexões no proxy Nginx, filas do broker MQTT e consumo de CPU/memória dos containers',
        3, 0, 1, 4, 0
    ),
    (
        '59000000-0000-4000-8000-000000000820',
        '59000000-0000-4000-8000-000000000705',
        'Rastrearia o fluxo completo da requisição do aplicativo até o banco para isolar o gargalo',
        4, 1, 0, 0, 4
    ),
    -- Questão 6
    (
        '59000000-0000-4000-8000-000000000821',
        '59000000-0000-4000-8000-000000000706',
        'Flutter, Figma, bibliotecas de componentes de Design System e testes de interface',
        1, 4, 1, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000822',
        '59000000-0000-4000-8000-000000000706',
        'Python, FastAPI, PostgreSQL/TimescaleDB, SQL analítico e bibliotecas de ciência de dados',
        2, 1, 4, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000823',
        '59000000-0000-4000-8000-000000000706',
        'Linux, Docker Compose, Mosquitto MQTT, Nginx, certificados TLS e pipelines GitHub Actions',
        3, 0, 0, 4, 1
    ),
    (
        '59000000-0000-4000-8000-000000000824',
        '59000000-0000-4000-8000-000000000706',
        'Um pouco de cada tecnologia para conseguir tirar uma ideia completa do papel com autonomia',
        4, 0, 0, 1, 4
    ),
    -- Questão 7
    (
        '59000000-0000-4000-8000-000000000825',
        '59000000-0000-4000-8000-000000000707',
        'Especialista em Front-end e Mobile focado em acessibilidade e experiência de uso',
        1, 4, 0, 0, 1
    ),
    (
        '59000000-0000-4000-8000-000000000826',
        '59000000-0000-4000-8000-000000000707',
        'Engenheiro(a) de Back-end e Dados responsável por contratos de API, segurança e analytics',
        2, 0, 4, 1, 0
    ),
    (
        '59000000-0000-4000-8000-000000000827',
        '59000000-0000-4000-8000-000000000707',
        'Engenheiro(a) de Plataforma, DevOps e IoT cuidando de escala, deploy e resiliência',
        3, 0, 1, 4, 0
    ),
    (
        '59000000-0000-4000-8000-000000000828',
        '59000000-0000-4000-8000-000000000707',
        'Desenvolvedor(a) Full-Stack transitando entre telas, serviços de back-end e integração',
        4, 1, 0, 0, 4
    ),
    -- Questão 8
    (
        '59000000-0000-4000-8000-000000000829',
        '59000000-0000-4000-8000-000000000708',
        'Um aplicativo elogiado pela beleza, acessibilidade e fluidez em Android, Web e Desktop',
        1, 4, 1, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000830',
        '59000000-0000-4000-8000-000000000708',
        'Uma API rápida e bem documentada alimentando indicadores confiáveis e dados abertos',
        2, 1, 4, 0, 0
    ),
    (
        '59000000-0000-4000-8000-000000000831',
        '59000000-0000-4000-8000-000000000708',
        'Uma infraestrutura distribuída suportando 1.000 clientes simultâneos com 0% de perda',
        3, 0, 0, 4, 1
    ),
    (
        '59000000-0000-4000-8000-000000000832',
        '59000000-0000-4000-8000-000000000708',
        'Um produto completo em produção sendo usado por visitantes reais em um evento da comunidade',
        4, 0, 0, 1, 4
    )
ON CONFLICT (id) DO NOTHING;
