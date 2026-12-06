function parseDomains(text) {
    var lines = text.split(/\r?\n/);
    var domains = [];
    var seen = {};
    for (var i = 0; i < lines.length; ++i) {
        var domain = lines[i].trim().toLowerCase();
        if (!domain)
            continue;
        var labels = domain.split(".");
        if (domain.length > 253 || labels.length < 2)
            return { error: "Строка " + (i + 1) + ": укажите домен без адреса, пути и пробелов." };
        for (var j = 0; j < labels.length; ++j) {
            if (labels[j].length > 63 ||
                    !/^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$/.test(labels[j]))
                return { error: "Строка " + (i + 1) + ": неверный домен. Используйте ASCII или punycode." };
        }
        if (!seen[domain]) {
            seen[domain] = true;
            domains.push(domain);
        }
    }
    return { domains: domains };
}

function quote(text) {
    return "'" + text.replace(/'/g, "'\\''") + "'";
}

function originalBackupSetup(createIfMissing) {
    return [
        "backup=/etc/hosts.adblock-original",
        "if [ ! -f \"$backup\" ]; then",
        "  legacy=",
        "  for candidate in /etc/hosts.adblock-backup.*; do",
        "    [ -f \"$candidate\" ] || continue",
        "    if [ -n \"$legacy\" ]; then",
        "      echo 'Найдено несколько старых копий hosts. Выберите исходную вручную и сохраните её как /etc/hosts.adblock-original.' >&2; exit 1",
        "    fi",
        "    legacy=$candidate",
        "  done",
        "  if [ -n \"$legacy\" ]; then",
        "    if grep -q '^# BEGIN Aurora Adblock$' \"$legacy\" || grep -q '^# END Aurora Adblock$' \"$legacy\"; then",
        "      echo 'Старая копия уже содержит блок Aurora Adblock; исходную копию нужно выбрать вручную.' >&2; exit 1",
        "    fi",
        "    source=$legacy",
        "  else",
        createIfMissing
            ? "    source=$current"
            : "    echo 'Исходная резервная копия hosts не найдена.' >&2; exit 1",
        "  fi",
        "  if grep -q '^# BEGIN Aurora Adblock$' \"$source\" || grep -q '^# END Aurora Adblock$' \"$source\"; then",
        "    echo 'Исходная копия недоступна: hosts уже содержит блок Aurora Adblock.' >&2; exit 1",
        "  fi",
        "  backup_tmp=$(mktemp /etc/hosts.adblock-original.tmp.XXXXXX)",
        "  if ! cp -p \"$source\" \"$backup_tmp\"; then rm -f \"$backup_tmp\"; echo 'Ошибка создания исходной копии hosts.' >&2; exit 1; fi",
        "  if ! ln \"$backup_tmp\" \"$backup\"; then rm -f \"$backup_tmp\"; echo 'Не удалось сохранить исходную копию hosts.' >&2; exit 1; fi",
        "  rm -f \"$backup_tmp\"",
        "fi"
    ];
}

function command(path, hash) {
    var script = [
        "set -eu",
        "tmp=$(mktemp)",
        "data=$(mktemp)",
        "trap 'rm -f \"$tmp\" \"$data\" \"${backup_tmp:-}\"' EXIT HUP INT TERM",
        "if ! cp " + quote(path) + " \"$data\"; then echo 'Не удалось прочитать подготовленные правила.' >&2; exit 1; fi",
        "checksum=$(sha256sum \"$data\")",
        "if [ \"${checksum%% *}\" != " + quote(hash) + " ]; then echo 'Правила изменились; подготовьте новую команду.' >&2; exit 1; fi",
        "if ! awk 'NF != 2 || $1 != \"0.0.0.0\" || $2 !~ /^[a-z0-9][a-z0-9.-]*$/ { exit 1 }' \"$data\"; then",
        "  echo 'Подготовленные правила повреждены.' >&2; exit 1",
        "fi",
        "current=$(mktemp)",
        "trap 'rm -f \"$tmp\" \"$data\" \"$current\" \"${backup_tmp:-}\"' EXIT HUP INT TERM",
        "if ! cp -p /etc/hosts \"$current\"; then echo 'Не удалось прочитать hosts.' >&2; exit 1; fi"
    ].concat(originalBackupSetup(true), [
        "if ! awk '",
        "$0 == \"# BEGIN Aurora Adblock\" { if (inside || seen) invalid=1; inside=1; seen=1; next }",
        "$0 == \"# END Aurora Adblock\" { if (!inside) invalid=1; inside=0; next }",
        "!inside { print }",
        "END { if (inside || invalid) exit 1 }",
        "' \"$current\" > \"$tmp\"; then",
        "  echo 'Ошибка: повреждены границы блока Aurora Adblock или не удалось прочитать hosts.' >&2; exit 1",
        "fi"
    ]);
    script = script.concat([
        "if [ -s \"$data\" ]; then",
        "  printf '%s\\n' '# BEGIN Aurora Adblock' >> \"$tmp\"",
        "  cat \"$data\" >> \"$tmp\"",
        "  printf '%s\\n' '# END Aurora Adblock' >> \"$tmp\"",
        "fi",
        "if ! cmp -s \"$current\" /etc/hosts; then echo 'Файл hosts изменился во время подготовки; повторите команду.' >&2; exit 1; fi",
        "if ! cat \"$tmp\" > /etc/hosts; then",
        "  echo 'Ошибка записи hosts; попытка восстановления предыдущего состояния.' >&2",
        "  if ! cat \"$current\" > /etc/hosts; then echo \"Не удалось восстановить hosts. Исходная копия: $backup\" >&2; fi",
        "  exit 1",
        "fi",
        "echo \"Готово. Резервная копия: $backup. Перезагрузите устройство.\""
    ]);
    return "sh -c " + quote(script.join("\n"));
}

function restoreCommand() {
    var script = [
        "set -eu",
        "trap 'rm -f \"${backup_tmp:-}\" \"${current:-}\" \"${restored:-}\"' EXIT HUP INT TERM"
    ].concat(originalBackupSetup(false), [
        "current=$(mktemp)",
        "restored=$(mktemp)",
        "if ! cp /etc/hosts \"$current\"; then echo 'Не удалось прочитать hosts.' >&2; exit 1; fi",
        "if ! cp \"$backup\" \"$restored\"; then echo 'Не удалось прочитать исходную копию hosts.' >&2; exit 1; fi",
        "if ! cmp -s \"$current\" /etc/hosts; then echo 'Файл hosts изменился во время подготовки; повторите команду.' >&2; exit 1; fi",
        "if ! cat \"$restored\" > /etc/hosts; then",
        "  echo 'Ошибка восстановления hosts; попытка вернуть предыдущее состояние.' >&2",
        "  if ! cat \"$current\" > /etc/hosts; then echo \"Не удалось восстановить hosts. Исходная копия: $backup\" >&2; fi",
        "  exit 1",
        "fi",
        "echo 'Исходный hosts восстановлен. Перезагрузите устройство.'"
    ]);
    return "sh -c " + quote(script.join("\n"));
}
