#!/usr/bin/python3
# The desktop speaks Brazilian Portuguese only. Its window for settings then says "Arquivos", "Tela" and "Usuário" to people in
# Portugal. This makes a second version for Portugal out of it, by rules, so that new texts are right after an update too.
# The desktop itself looks for "pt_PT.json" before "pt.json".
# portuguese.py FOLDER    writes pt_PT.json next to the pt.json in that folder
import json
import re
import sys

# Words that have another gender in Portugal: what stands before and after them changes too.
TO_HIS = {"a": "o", "as": "os", "à": "ao", "às": "aos", "da": "do", "das": "dos", "na": "no", "nas": "nos", "uma": "um", "numa": "num", "pela": "pelo",
          "pelas": "pelos", "esta": "este", "estas": "estes", "desta": "deste", "destas": "destes", "nesta": "neste", "nestas": "nestes", "essa": "esse",
          "toda": "todo", "todas": "todos", "outra": "outro", "outras": "outros", "última": "último", "própria": "próprio", "nenhuma": "nenhum",
          "sua": "seu", "suas": "seus", "nova": "novo", "primeira": "primeiro", "várias": "vários"}
TO_HERS = {his: hers for hers, his in TO_HIS.items()}


def like(old, new):
    """The new word with the capital letters of the old one."""
    return new[:1].upper() + new[1:] if old[:1].isupper() else new


def other_gender(text, word, new, table, endings):
    before = "|".join(sorted(table, key=len, reverse=True))

    def change(m):
        head = re.sub(r"\w+", lambda w: like(w[0], table.get(w[0].lower(), w[0])), m[1])
        tail = re.sub(endings[0], endings[1], m[3]) if m[3] else ""
        return head + like(m[2], new + ("s" if m[2].endswith("s") and not new.endswith("s") else "")) + tail
    # What describes it: "conectada", "integrada", "inativa"
    after = r"((?:\sde (?:bloqueio|início de sessão))?(?:\s(?:é|são|foi|foram|está|estão|estiver|ser|for))?(?:\s\w+[aio]d[ao]s?\b|\s(?:in)?ativ[ao]s?\b|\s(?:extern|vazi|ocult|cobert|chei)[ao]s?\b|\spadrão\b)*)"
    return re.sub(rf"((?:\b(?:{before})\s+)*)\b({word}s?)\b{after}", change, text, flags=re.I)


# Rules in this order. A capital letter at the start is kept.
WORDS = [
    (r"pressionar e segurar", "manter premido"), (r"pressione e segure", "mantenha premido"), (r"funcionando", "a funcionar"),
    (r"de mídia", "multimédia"), (r"mídias?", "multimédia"), (r"cadastr(\w+)", r"regist\1"), (r"detect(\w+)", r"detet\1"), (r"tem certeza", "tem a certeza"),
    (r"(\w+)áticamente", r"\1aticamente"), (r"player", "leitor"), (r"players", "leitores"), (r"pra", "para"), (r"conflitar", "entrar em conflito"),
    (r"multimídia", "multimédia"), (r"parear", "emparelhar"), (r"pareando", "emparelhando"), (r"paread(\w+)", r"emparelhad\1"), (r"pareamento", "emparelhamento"),
    (r"escanear", "procurar"), (r"escaneando", "procurando"), (r"a curtida", "o gosto"), (r"curtir", "dar um gosto"), (r"câmera", "câmara"), (r"câmeras", "câmaras"),
    (r"mescle", "junte"), (r"mesclar", "juntar"), (r"pular", "saltar"), (r"pulará", "saltará"), (r"pule", "salte"), (r"status", "estado"), (r"do fone", "dos auscultadores"),
    (r"todos usuários", "todos os utilizadores"), (r"displays na tela", "indicadores no ecrã"),
    (r"entrantes", "de entrada"), (r"logo de cara", "logo à partida"),
    (r"em uma", "numa"), (r"em um", "num"), (r"em outra", "noutra"), (r"em outro", "noutro"),
    
    (r"arquivo", "ficheiro"), (r"arquivos", "ficheiros"),
    (r"usuário", "utilizador"), (r"usuários", "utilizadores"),
    (r"senha", "palavra-passe"), (r"senhas", "palavras-passe"),
    (r"celular", "telemóvel"), (r"celulares", "telemóveis"), (r"mouse", "rato"),
    (r"salvar", "guardar"), (r"salvo", "guardado"), (r"salvos", "guardados"), (r"salvas", "guardadas"), (r"salve", "guarde"), (r"salvando", "guardando"),
    (r"vez que salva", "vez que é guardada"), (r"salva(?= (?:[oa]s?|n[oa]|seus?|suas?|também)\b)", "guarda"), (r"salva", "guardada"),
    (r"(?:excluir|deletar)", "eliminar"), (r"(?:exclui|deleta)", "elimina"), (r"exclua", "elimine"), (r"exclusão", "eliminação"),
    (r"excluíd(\w+)", r"eliminad\1"), (r"excluindo", "eliminando"),
    (r"baixar", "transferir"), (r"baixado", "transferido"), (r"baixados", "transferidos"), (r"baixada", "transferida"), (r"baixando", "transferindo"), (r"baixe", "transfira"),
    (r"configurações", "definições"), (r"compartilh(\w+)", r"partilh\1"), (r"descompartilh(\w+)", r"deixar de partilh\1"),
    (r"registro", "registo"), (r"registros", "registos"), (r"registr(\w+)", r"regist\1"),
    (r"reconectar", "voltar a ligar"), (r"reconectando", "voltando a ligar"),
    (r"desconect(ar|ad\w+|ando|a)", r"deslig\1"), (r"desconecte", "desligue"), (r"conect(ar|ad\w+|ando|a|am)", r"lig\1"), (r"conecte", "ligue"),
    (r"conexão", "ligação"), (r"conexões", "ligações"),
    (r"gerenciador", "gestor"), (r"gerenciadores", "gestores"), (r"gerenciar", "gerir"), (r"gerenciad(\w+)", r"gerid\1"), (r"gerencia", "gere"), (r"gerencie", "gira"),
    (r"controle", "controlo"), (r"controles", "controlos"), (r"monitorar", "monitorizar"), (r"monitorad(\w+)", r"monitorizad\1"), (r"monitorando", "monitorizando"),
    (r"seção", "secção"), (r"seções", "secções"), (r"contato", "contacto"), (r"contatos", "contactos"),
    (r"acessar", "aceder a"), (r"acesse", "aceda a"), (r"digitar", "escrever"), (r"digite", "escreva"), (r"digita", "escreve"), (r"digitando", "escrevendo"), (r"digitação", "escrita"),
    (r"buscar", "procurar"), (r"busca", "procura"), (r"buscas", "procuras"), (r"buscando", "procurando"), (r"busque", "procure"),
    (r"habilitar", "ativar"), (r"habilitad(\w+)", r"ativad\1"), (r"habilita", "ativa"), (r"habilite", "ative"),
    (r"desabilitar", "desativar"), (r"desabilitad(\w+)", r"desativad\1"), (r"desabilita", "desativa"), (r"desabilite", "desative"),
    (r"umidade", "humidade"), (r"alto-falante", "altifalante"), (r"alto-falantes", "altifalantes"),
    (r"fones? de ouvido", "auscultadores"), (r"customiz(\w+)", r"personaliz\1"), (r"encerrar", "terminar"), (r"encerrad(\w+)", r"terminad\1"), (r"encerra", "termina"), (r"encerrando", "terminando"),
    (r"pressione", "prima"), (r"pressionar", "premir"), (r"pressionad(\w+)", r"premid\1"), (r"pressionando", "premindo"),
    (r"rolagem", "deslocação"), (r"rolar", "deslocar"), (r"role", "desloque"), (r"rola", "desloca"), (r"rolando", "deslocando"),
    (r"(\w*)(eletr|econ|cron|an|aut|harm|at|fen)ô(\w+)", r"\1\2ó\3"), (r"(\w*)(g|t|ef|acad|oxig|ox|cong)ên(?!ci)(\w+)", r"\1\2én\3"),
    (r"fato", "facto"), (r"equipe", "equipa"), (r"login", "início de sessão"), (r"display", "ecrã"), (r"displays", "ecrãs"),
    (r"planejad(\w+)", r"planead\1"), (r"segure", "mantenha premido"), (r"touchpad", "touchpad"),
    (r"última inicialização há", "aberto pela última vez há"), (r"inicializar", "abrir"), (r"economia de energia", "poupança de energia"), (r"economiza", "poupa"),
    (r"provedor", "fornecedor"), (r"provedores", "fornecedores"), (r"alça", "pega"), (r"por padrão", "por predefinição"), (r"e carregando", "e a carregar"),
    (r"já curtido", "já votou"), (r"remover curtida", "retirar voto"),
]
# What the rules cannot know: which word is meant further on in the sentence.
SENTENCES = [
    (r"(janela em tiles ou em ecrã inteiro arrastad)o", r"\1a"), (r"(de outro ecrã) a move para", r"\1 move-a para"), (r"(o ecrã de início de sessão) a acompanha", r"\1 acompanha-o"),
    (r"(ecrã de início de sessão, partilhad)a com", r"\1o com"), (r"(ecrã de bloqueio que) ela suporta", r"\1 suporta"), (r"organizá-la separadamente", "organizá-lo separadamente"),
    (r"\bRecurso experimental", "Funcionalidade experimental"), (r"(Nenhum\w* (?:leitor|reprodutor|aplicação)) eliminad", r"\1 excluíd"), (r"\breprodutor\b", "leitor"),
    (r"param de funcionar", "deixam de funcionar"), (r"\bhistórico área de transferência", "histórico da área de transferência"),
    (r"\barranque automática", "arranque automático"), (r"deixe vazio por predefinição", "deixe vazio para usar a predefinição"),
]
KEEP = {"quando", "comando", "segundo", "fundo", "mundo", "estando", "sendo", "tendo", "havendo"}


def for_portugal(text):
    text = other_gender(text, "aplicativo", "aplicação", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = re.sub(r"\bAplicaçãos\b", "Aplicações", text).replace("aplicaçãos", "aplicações")
    text = other_gender(text, "gerenciamento", "gestão", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "monitoramento", "monitorização", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "compartilhamento", "partilha", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "protetor de tela", "proteção de ecrã", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "salvamento", "gravação", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "clima", "meteorologia", TO_HERS, (r"o(s?)\b", r"a\1"))
    text = other_gender(text, "central(?= de controle)", "centro", TO_HIS, (r"a(s?)\b", r"o\1"))
    for old, new in WORDS:
        text = re.sub(rf"\b{old}\b", lambda m, new=new: like(m[0], m.expand(new)), text, flags=re.I)
    text = other_gender(text, "tela", "ecrã", TO_HIS, (r"a(s?)\b", r"o\1"))
    text = re.sub(r"\b(ecrãs? )chei(os?)\b", r"\1inteir\2", text, flags=re.I)
    text = other_gender(text, "lixeira", "lixo", TO_HIS, (r"a(s?)\b", r"o\1"))
    text = other_gender(text, "reinicialização", "reinício", TO_HIS, (r"a(s?)\b", r"o\1"))
    text = other_gender(text, "inicialização", "arranque", TO_HIS, (r"a(s?)\b", r"o\1"))
    # "Carregando..." is "A carregar...", and "está usando" is "está a usar"
    ending = {"a": "ar", "e": "er", "i": "ir", "o": "or"}

    def doing(m):
        if m[2].lower() + m[3] + "ndo" in KEEP:
            return m[0]
        return m[1] + like(m[2], "a ") + m[2][:1].lower() + m[2][1:] + ending[m[3]]
    text = re.sub(r"(^|[.!:-] |\b(?:est\w+|continu\w+|fic\w+|já|ainda|não|nada|, tentando) )(\w+)([aeio])ndo\b", doing, text)
    # Nobody says "você" there, and "seu" has an article before it.
    text = re.sub(r"\bpara você (?=\w+r\b)", "para ", text)
    text = re.sub(r"\b(para) você\b", r"\1 si", text, flags=re.I)
    text = re.sub(r"\bVocê (\w)", lambda m: m[1].upper(), text)
    text = re.sub(r"\bvocê ", "", text)
    article = {"seu": "o", "sua": "a", "seus": "os", "suas": "as"}

    def owned(m):
        before, word = m[1].strip().lower(), m[2]
        a = article[word.lower()]
        if before in ("de", "em", "por"):
            return {"de": "d", "em": "n", "por": "pel"}[before] + a + " " + word
        if before in set(TO_HIS) | set(TO_HERS):
            return m[0]
        return m[1] + (a.upper() + " " + word.lower() if word[0].isupper() else a + " " + word)
    text = re.sub(r"\b(aceder) a (as?|os?)\b", lambda m: m[1] + " " + {"a": "à", "as": "às", "o": "ao", "os": "aos"}[m[2]], text)
    for old, new in SENTENCES:
        text = re.sub(old, new, text)
    return re.sub(r"(\b[\w-]+ |^|[(\"] ?|[.!?:;,] |<br ?/>)\b(seus?|suas?)\b", owned, text, flags=re.I)


# By its English text. The label next to one setting, under the heading "Definições".
ONE_BY_ONE = {"Setting": "Definição"}


def convert(value):
    if isinstance(value, dict):
        return {k: ONE_BY_ONE[k] if k in ONE_BY_ONE and isinstance(v, str) else convert(v) for k, v in value.items()}
    if not isinstance(value, str):
        return value
    new = for_portugal(value)
    # A rule must never touch a place that gets filled in later, or part of a page.
    return new if re.findall(r"%\w+%?|<[^>]*>|https?:\S+", new) == re.findall(r"%\w+%?|<[^>]*>|https?:\S+", value) else value


if __name__ == "__main__":
    with open(sys.argv[1] + "/pt.json", encoding="utf-8") as file:
        result = convert(json.load(file))
    with open(sys.argv[1] + "/pt_PT.json", "w", encoding="utf-8") as file:
        json.dump(result, file, ensure_ascii=False, separators=(",", ":"))
