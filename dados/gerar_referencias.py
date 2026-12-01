"""Gera o feed de dados de referência que o app lê (pasta dados/ do site).

Roda na GitHub Action, com o agrobr (https://github.com/bruno-portfolio/agrobr).
Só usa fontes de licença livre para uso comercial: IBGE PAM, ZARC (MAPA),
custos de produção da CONAB e NASA POWER.

Saída:
    <saida>/indice.json   UFs disponíveis, fontes e data de geração
    <saida>/uf/<UF>.json  municípios (produtividade, preço médio, ZARC),
                          custos CONAB e chuva mensal da UF

Uso:
    python dados/gerar_referencias.py --saida app/build/web/dados
    python dados/gerar_referencias.py --saida /tmp/dados --ufs MT,GO
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import re
import sys
import unicodedata
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any

import pandas as pd
from agrobr import conab, ibge, nasa_power, zarc

VERSAO_FEED = 1

UFS = (
    "AC AL AM AP BA CE DF ES GO MA MG MS MT PA PB PE PI PR RJ RN RO RR RS SC SE SP TO"
).split()

# Culturas do app (avaliacao_plantio: soja, milho, feijão).
CULTURAS_PAM = ("soja", "milho", "feijao")
# ZARC separa milho e feijão por safra; o app mostra a 1ª safra.
CULTURAS_ZARC = {"soja": "soja", "milho": "milho_1", "feijao": "feijao_1"}
CULTURAS_CUSTO = ("soja", "milho")

FONTES = {
    "ibge_pam": {
        "nome": "IBGE – Produção Agrícola Municipal (PAM)",
        "licenca": "Dados abertos federais (LAI, Decreto 8.777/2016)",
        "url": "https://sidra.ibge.gov.br/pesquisa/pam/tabelas",
    },
    "zarc": {
        "nome": "MAPA/Embrapa – Zoneamento Agrícola de Risco Climático",
        "licenca": "CC BY",
        "url": "https://dados.agricultura.gov.br/dataset/tabua-de-risco-zoneamento-agricola-de-risco-climatico",
    },
    "conab_custos": {
        "nome": "CONAB – Custos de produção",
        "licenca": "Estatísticas públicas (LAI)",
        "url": "https://www.gov.br/conab/pt-br/atuacao/informacoes-agropecuarias/custos-de-producao",
    },
    "nasa_power": {
        "nome": "NASA POWER",
        "licenca": "Domínio público",
        "url": "https://power.larc.nasa.gov/",
    },
    "coleta": {
        "nome": "agrobr",
        "licenca": "MIT",
        "url": "https://github.com/bruno-portfolio/agrobr",
    },
}

log = logging.getLogger("referencias")


def _num(v: Any) -> float | None:
    if v is None or pd.isna(v):
        return None
    return float(v)


def _arred(v: float | None, casas: int = 1) -> float | None:
    return None if v is None else round(v, casas)


def _sem_acento(t: str) -> str:
    return "".join(
        c for c in unicodedata.normalize("NFD", t) if unicodedata.category(c) != "Mn"
    ).lower()


def _nome_municipio(localidade: str) -> str:
    """'Sorriso - MT' → 'Sorriso'; 'Brasília (DF)' → 'Brasília'."""
    nome = re.sub(r"\s+-\s+[A-Z]{2}$", "", str(localidade).strip())
    return re.sub(r"\s*\([A-Z]{2}\)$", "", nome)


# ---------------------------------------------------------------- IBGE PAM


async def pam_uf(uf: str, municipios: dict[str, dict]) -> None:
    """Produtividade, área e preço médio recebido (valor ÷ produção) do último
    ano publicado, por município."""
    for cultura in CULTURAS_PAM:
        try:
            df = await ibge.pam(
                cultura,
                uf=uf,
                nivel="municipio",
                variaveis=["area_colhida", "producao", "rendimento", "valor_producao"],
            )
        except Exception as e:  # uma cultura sem dado não derruba a UF
            log.warning("PAM %s %s: %s", cultura, uf, e)
            continue
        if df.empty:
            continue
        df = df[df["ano"] == df["ano"].max()]
        for _, l in df.iterrows():
            cod = l.get("cod_municipio")
            if cod is None or pd.isna(cod):
                cod = l.get("localidade_cod")
            if cod is None or pd.isna(cod):
                continue
            rendimento = _num(l.get("rendimento"))  # kg/ha
            producao = _num(l.get("producao"))  # t
            valor = _num(l.get("valor_producao"))  # mil R$
            area = _num(l.get("area_colhida"))
            if not rendimento:
                continue
            preco_sc = None
            if (
                producao
                and valor
                and l.get("unidade_producao") == "ton"
                and l.get("unidade_valor_producao") == "mil_reais"
            ):
                # mil R$ × 1000 ÷ (t × 1000 ÷ 60 kg) = R$ por saca de 60 kg
                preco_sc = valor * 60 / producao
            m = municipios.setdefault(
                str(int(cod)), {"nome": _nome_municipio(l["localidade"])}
            )
            m.setdefault("pam", {})[cultura] = {
                "ano": int(l["ano"]),
                "rendimento_kg_ha": _arred(rendimento, 0),
                "area_colhida_ha": _arred(area, 0),
                "preco_medio_sc": _arred(preco_sc, 2),
            }


# -------------------------------------------------------------------- ZARC

_DECENDIOS = [f"dec{i}" for i in range(1, 37)]


def _codigo_risco(v: float | None) -> str:
    """Um caractere por decêndio: '2'=20%, '3'=30%, '4'=40%, '-'=não indicado."""
    if v is None or v <= 0:
        return "-"
    return {20: "2", 30: "3", 40: "4"}.get(int(v), "-")


async def zarc_uf(uf: str, municipios: dict[str, dict]) -> str | None:
    """Menor risco publicado em cada decêndio, entre os solos e ciclos do
    município (melhor caso). Retorna a safra usada."""
    safra = None
    for cultura, produto in CULTURAS_ZARC.items():
        try:
            df = await zarc.zoneamento(produto=produto, uf=uf)
        except Exception as e:
            log.warning("ZARC %s %s: %s", produto, uf, e)
            continue
        if df.empty:
            continue
        safra = str(df["safra"].iloc[0])
        riscos = df[_DECENDIOS].apply(pd.to_numeric, errors="coerce")
        riscos = riscos.where(riscos > 0)
        riscos["geocodigo"] = df["geocodigo"].astype(str)
        riscos["municipio"] = df["municipio"]
        for geo, g in riscos.groupby("geocodigo"):
            minimo = g[_DECENDIOS].min()
            texto = "".join(_codigo_risco(_num(minimo[d])) for d in _DECENDIOS)
            if set(texto) == {"-"}:
                continue
            m = municipios.setdefault(
                str(int(geo)), {"nome": str(g["municipio"].iloc[0]).strip()}
            )
            m.setdefault("zarc", {})[cultura] = {
                "safra": safra,
                "riscos": texto,
                "solos": sorted({int(s) for s in df.loc[g.index, "solo_codigo"]}),
                "ciclos": sorted({int(c) for c in df.loc[g.index, "ciclo_codigo"]}),
            }
    return safra


# ------------------------------------------------------------ CONAB custos


async def _planilha(cultura: str) -> str:
    catalogo = await conab.catalogo_custos(cultura)
    planilhas = list(catalogo["planilha"])
    if cultura == "milho":
        primeira = [p for p in planilhas if re.search(r"1a|1ª|primeira", _sem_acento(p))]
        planilhas = primeira or planilhas
    return planilhas[-1]


async def custos_por_uf() -> dict[str, dict[str, dict]]:
    """Custo por hectare da referência mais recente de cada UF publicada."""
    saida: dict[str, dict[str, dict]] = {}
    for cultura in CULTURAS_CUSTO:
        try:
            planilha = await _planilha(cultura)
            contextos = await conab.catalogo_custos(cultura, planilha=planilha)
        except Exception as e:
            log.warning("CONAB catálogo %s: %s", cultura, e)
            continue
        contextos = contextos[contextos["status"].eq("identified")]
        for uf, g in contextos.groupby("uf"):
            g = g.sort_values("ano_referencia")
            # A mais recente pode estar recusada pelo parser; tenta as anteriores.
            for aba in reversed(list(g["aba"])[-3:]):
                try:
                    t = await conab.custo_producao_total(
                        cultura, uf=uf, planilha=planilha, aba=aba
                    )
                except Exception as e:
                    log.warning("CONAB %s %s: %s", cultura, aba, e)
                    continue
                if t.get("ct_ha") is None and t.get("coe_ha") is None:
                    continue
                saida.setdefault(str(uf), {})[cultura] = {
                    "local": t.get("local"),
                    "ano_referencia": t.get("ano_referencia"),
                    "referencia": t.get("referencia"),
                    "safra": t.get("safra"),
                    "custo_operacional_efetivo_ha": _arred(_num(t.get("coe_ha")), 2),
                    "custo_variavel_ha": _arred(_num(t.get("cv_ha")), 2),
                    "custo_total_ha": _arred(_num(t.get("ct_ha")), 2),
                }
                break
    return saida


# -------------------------------------------------------------- NASA POWER


async def clima_uf(uf: str) -> dict | None:
    """Chuva e temperatura dos últimos 12 meses completos, no ponto
    representativo da UF."""
    hoje = date.today()
    meses: list[dict] = []
    ponto = None
    for ano in (hoje.year - 1, hoje.year):
        try:
            df = await nasa_power.clima_uf(uf, ano)
        except Exception as e:
            log.warning("NASA POWER %s %s: %s", uf, ano, e)
            continue
        for _, l in df.iterrows():
            mes = pd.Timestamp(l["mes"])
            if (mes.year, mes.month) >= (hoje.year, hoje.month):
                continue  # mês corrente sai parcial
            ponto = [_arred(_num(l.get("lat")), 3), _arred(_num(l.get("lon")), 3)]
            meses.append(
                {
                    "mes": f"{mes.year:04d}-{mes.month:02d}",
                    "chuva_mm": _arred(_num(l.get("precip_acum_mm"))),
                    "temp_media_c": _arred(_num(l.get("temp_media"))),
                }
            )
    if not meses:
        return None
    return {"ponto": ponto, "meses": sorted(meses, key=lambda m: m["mes"])[-12:]}


# ------------------------------------------------------------------- saída


def _gravar(caminho: Path, dados: dict) -> None:
    caminho.parent.mkdir(parents=True, exist_ok=True)
    caminho.write_text(
        json.dumps(dados, ensure_ascii=False, separators=(",", ":")), encoding="utf-8"
    )


async def gerar(saida: Path, ufs: list[str]) -> int:
    gerado_em = datetime.now(timezone.utc).isoformat(timespec="seconds")
    custos = await custos_por_uf()
    indice: dict[str, Any] = {
        "versao": VERSAO_FEED,
        "gerado_em": gerado_em,
        "fontes": FONTES,
        "ufs": {},
    }
    for uf in ufs:
        log.info("UF %s", uf)
        municipios: dict[str, dict] = {}
        await pam_uf(uf, municipios)
        safra_zarc = await zarc_uf(uf, municipios)
        clima = await clima_uf(uf)
        if not municipios:
            log.warning("UF %s sem municípios; não publicada", uf)
            continue
        _gravar(
            saida / "uf" / f"{uf}.json",
            {
                "versao": VERSAO_FEED,
                "uf": uf,
                "gerado_em": gerado_em,
                "safra_zarc": safra_zarc,
                "custos": custos.get(uf, {}),
                "clima": clima,
                "municipios": dict(
                    sorted(municipios.items(), key=lambda kv: _sem_acento(kv[1]["nome"]))
                ),
            },
        )
        indice["ufs"][uf] = {"municipios": len(municipios)}
    if not indice["ufs"]:
        log.error("Nenhuma UF gerada")
        return 1
    _gravar(saida / "indice.json", indice)
    log.info("Feed gravado em %s (%d UFs)", saida, len(indice["ufs"]))
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--saida", type=Path, required=True)
    p.add_argument("--ufs", default=",".join(UFS), help="ex.: MT,GO,PR")
    args = p.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    ufs = [u.strip().upper() for u in args.ufs.split(",") if u.strip()]
    invalidas = sorted(set(ufs) - set(UFS))
    if invalidas:
        p.error(f"UF inválida: {', '.join(invalidas)}")
    return asyncio.run(gerar(args.saida, ufs))


if __name__ == "__main__":
    sys.exit(main())
