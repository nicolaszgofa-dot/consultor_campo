# Dados de referência

Feed em JSON que a tela **Mercado** do app mostra. Não preenche as outras funcionalidades. É gerado
pelo [agrobr](https://github.com/bruno-portfolio/agrobr) na publicação do
GitHub Pages (a cada merge na `main` e toda segunda-feira) e fica em
`<site>/dados/`.

| Arquivo | Conteúdo |
|---|---|
| `indice.json` | UFs disponíveis, fontes e licenças, data de geração |
| `uf/<UF>.json` | Por município: produtividade, área e preço médio recebido (IBGE PAM, último ano) e risco ZARC por decêndio. Por UF: custo de produção CONAB e chuva mensal dos últimos 12 meses (NASA POWER) |

Só entram fontes com licença livre para uso comercial. CEPEA, IMEA e B3 ficam
de fora (veja a [tabela de licenças do agrobr](https://www.agrobr.dev/docs/licenses/)).
Por isso o preço da saca mostrado é o **preço médio recebido no ano da PAM**
(valor da produção ÷ produção), não a cotação do dia.

ZARC: cada decêndio traz o **menor risco publicado entre os solos e ciclos** do
município (`2` = 20%, `3` = 30%, `4` = 40%, `-` = não indicado). É o melhor
caso; confira o solo e o ciclo do cliente na tábua oficial.

## Gerar no computador

Requer Python 3.12.

```bash
pip install -r dados/requirements.txt
python dados/gerar_referencias.py --saida app/web/dados --ufs MT
```

`app/web/dados/` está no `.gitignore`: serve só para testar com
`flutter run -d chrome`. A primeira consulta ao ZARC baixa a tábua inteira
(cerca de 3 minutos).

Para testar sem Python, rode a Action **Dados de referência** (aba Actions,
"Run workflow") com as UFs desejadas e baixe o artefato.
