# Kuanto — Ideias de Implementações e Roadmap

> Documento de referência com possíveis evoluções para o app **Kuanto** (`gastos_flutter` + `gastos-backend`), baseado no estado atual do projeto (offline-first com sync, cartões com ciclo de fatura, NFC-e do PR com itens, planejamento/orçamentos, metas, recorrentes automáticas, compartilhamento, relatórios e widgets Android).
>
> **Última atualização:** 2026-11-28

---

## 1. Evolução de Recursos Existentes

- [ ] **1. Histórico de preços e "Inflação Pessoal" via NFC-e**
  - **Impacto:** Alto | **Esforço:** Médio
  - **Descrição:** Cruzar os itens individuais já extraídos e salvos nos cupons fiscais (`receipts` + itens) ao longo dos meses.
  - **Valor:** Mostrar a variação de preço de um mesmo produto no mercado habitual, onde o usuário pagou mais barato e um ranking dos produtos/estabelecimentos onde mais gasta.

- [ ] **2. Expansão do parser de NFC-e para outros estados (SP, SC, RS, MG, RJ)**
  - **Impacto:** Alto | **Esforço:** Médio–Alto
  - **Descrição:** Evoluir o parser atual focado em SEFAZ-PR (`nfce_pr_parser_service.dart`) para uma arquitetura com estratégia por UF (`NfceParserStrategy`), identificada pela URL do QR Code, com fallback genérico.
  - **Valor:** Essencial para publicação na Play Store atendendo usuários de todo o Brasil.

- [ ] **3. Cartão de crédito: parcelamentos futuros e projeção de faturas**
  - **Impacto:** Alto | **Esforço:** Médio
  - **Descrição:** Exibir uma linha do tempo das próximas 6 a 12 faturas mostrando o valor já comprometido com parcelas antes mesmo dos gastos do mês, além de permitir adiantar parcelas e marcar fatura como paga gerando a movimentação correspondente.

- [ ] **4. Modo Casal / Família completo (acerto de contas)**
  - **Impacto:** Alto | **Esforço:** Médio
  - **Descrição:** Expandir o módulo `sharing` (`connection_routes`) para permitir marcar despesas como compartilhadas (50/50 ou percentual customizado) e exibir um resumo mensal de "Quem deve quanto a quem" integrado ao orçamento.

- [ ] **5. Contas / Carteiras e Transferências (Patrimônio real)**
  - **Impacto:** Alto | **Esforço:** Alto
  - **Descrição:** Adicionar contas bancárias, carteira, poupança e investimentos com saldo individual e transferências entre contas (que não contam como receita nem despesa nos relatórios).

---

## 2. Agilidade no Dia a Dia (Retenção)

- [x] **6. Captura automática de gastos por Comprovante Compartilhado (Android)**
  - **Impacto:** Muito Alto | **Esforço:** Médio–Alto
  - **Descrição:** Receber comprovantes bancários via menu "Compartilhar" do Android (ACTION_SEND) — suporta texto, imagem e PDF. Parser local extrai valor, descrição, data e forma de pagamento (Pix, cartão, boleto, transferência) e cria um rascunho de lançamento pronto para confirmação com 1 toque.

- [x] **7. Importação de extrato OFX / CSV bancário e fatura de cartão**
  - **Impacto:** Alto | **Esforço:** Médio
  - **Descrição:** Permitir importar arquivos `.ofx` ou `.csv` (padrões Nubank, Inter, Itaú, BB) com detecção automática de duplicatas, criação automática de séries de parcelamentos (ex.: `4/12` → 12 parcelas com 1–4 pagas e 5–12 futuras) e sugestão de categoria baseada no histórico do usuário.

- [x] **8. Lançamento rápido por Voz ou Texto natural**
  - **Impacto:** Médio–Alto | **Esforço:** Médio
  - **Descrição:** Botão rápido (ou atalho no widget) onde o usuário dita ou digita uma frase curta (ex.: *"Almoço 38,50 no Nubank"*) e um parser local preenche valor, descrição, categoria e forma de pagamento automaticamente.

- [ ] **9. Templates / Lançamentos favoritos (1 toque)**
  - **Impacto:** Médio | **Esforço:** Baixo
  - **Descrição:** Atalhos rápidos para gastos muito frequentes e de valor fixo/parecido (ex.: café, estacionamento, combustível, academia).

---

## 3. Inteligência e Planejamento Financeiro

- [ ] **10. Previsão de fechamento do mês ("Quanto posso gastar por dia")**
  - **Impacto:** Alto | **Esforço:** Baixo–Médio
  - **Descrição:** Card no Dashboard calculando `(Receitas previstas + Saldo) − (Contas fixas/recorrentes pendentes + Faturas + Metas)` dividido pelos dias restantes do mês, resultando no limite diário seguro.

- [ ] **11. Fechamento mensal (Resumo estilo "Wrapped" do mês)**
  - **Impacto:** Médio–Alto | **Esforço:** Médio
  - **Descrição:** Todo dia 1º, gerar um card interativo comparando o mês encerrado com o anterior: economia total, categoria que mais cresceu, maior gasto único, progresso das metas e evolução do saldo.

- [ ] **12. Detector de gastos fora da curva e assinaturas esquecidas**
  - **Impacto:** Médio–Alto | **Esforço:** Médio
  - **Descrição:** Alertas inteligentes comparando o ritmo atual com a média dos últimos 3 meses (ex.: *"Você já gastou 40% a mais em Alimentação"*) e detecção de cobranças repetidas que ainda não estão cadastradas em Recorrentes.

- [ ] **13. Tags / Centros de custo / Viagens**
  - **Impacto:** Médio | **Esforço:** Baixo–Médio
  - **Descrição:** Agrupar gastos de várias categorias sob uma tag temporária (ex.: `#ViagemFloripa`, `#ReformaCozinha`, `#Carro`) para acompanhar o custo total de um projeto ou evento sem poluir as categorias fixas.

---

## 4. Polimento, Segurança e Experiência

- [ ] **14. Bloqueio por Biometria + Modo Privacidade (ocultar valores)**
  - **Impacto:** Alto | **Esforço:** Baixo
  - **Descrição:** Proteção com impressão digital/FaceID ao abrir o app (`local_auth`) e botão de "olho" no Dashboard (ou gesto de chacoalhar) para mascarar valores em público.

- [ ] **15. Anexo de comprovantes / fotos na transação**
  - **Impacto:** Médio | **Esforço:** Médio
  - **Descrição:** Anexar foto de nota fiscal, boleto pago ou garantia de produto diretamente na transação (útil para imposto de renda e garantias).

- [ ] **16. Versão Web / PWA leve (usando o mesmo backend)**
  - **Impacto:** Médio–Alto | **Esforço:** Alto
  - **Descrição:** Interface web simples (ou build Flutter Web) conectada à API REST existente para revisar relatórios, importar extratos e planejar o orçamento pelo computador.

---

## Sugestão de Priorização Inicial (Top 3 Custo-Benefício)

1. **Previsão de saldo / "Quanto posso gastar por dia" + Projeção de faturas futuras** *(itens 10 e 3)* — aproveita dados já existentes no banco, sem depender de integrações externas.
2. **Histórico de preços dos itens de NFC-e** *(item 1)* — valoriza um diferencial raro que o app já possui.
3. **Biometria + Modo Privacidade** *(item 14)* — implementação rápida com alta percepção de qualidade para a Play Store.
