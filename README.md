# FlClashX для NixOS

Flake для `x86_64-linux` с [FlClashX 0.5.12](https://github.com/flclashx/FlClashX/releases/tag/v0.5.12)
и поддержкой TUN. Пакет извлекает официальный `.deb`, адаптирует ELF-файлы
и запускает GUI из Nix Store с окружением GTK и графического драйвера.
Модуль NixOS управляет системной службой `flclashx-helper`.

**При обновлении с 0.4.2** добавьте `programs.flclashx.user` и сохраните
данные до первого запуска. Подробности в [описании перехода](docs/migration-0.5.12.md).

## Подключение

Добавьте input в flake конфигурации NixOS.

```nix
inputs.flclashx = {
  url = "github:leonzag/flclashx-nix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

Передайте `inputs` модулям через `specialArgs` в `nixosSystem` и подключите
модуль на нужном хосте. Замените `alice` именем существующего пользователя.
Для него и основной группы задайте постоянные положительные UID и GID в
`users.users` и `users.groups`. Сохраните текущие числовые идентификаторы.

```nix
{ inputs, ... }:
{
  imports = [ inputs.flclashx.nixosModules.default ];

  programs.flclashx = {
    enable = true;
    user = "alice";
    autostart = false;         # по умолчанию автозапуском управляет клиент
    tunInterface = "FlClashX"; # имя устройства в настройках TUN
  };
}
```

Закройте приложение через трей. Замените `hostname` именем конфигурации.

```bash
sudo nixos-rebuild test --flake .#hostname
systemctl is-active flclashx-helper.service
flclashx
```

Проверьте GUI, включение и выключение TUN, DNS и маршруты. После успешного
теста закройте приложение и примените `sudo nixos-rebuild switch --flake .#hostname`.

## Автозапуск

По умолчанию запуск при входе в графический сеанс определяет переключатель
«Автозапуск» в FlClashX или соответствующая настройка подписки. Если раньше
вы полагались на системный автозапуск при выключенной настройке клиента,
для сохранения прежнего поведения явно задайте `programs.flclashx.autostart = true;`.
Это установит `/etc/xdg/autostart/FlClashX.desktop` **для всех пользователей**.
Тогда выключение переключателя в GUI оставит системный запуск в силе.

Для пользователя `programs.flclashx.user` в обоих режимах работает
`flclashx-autostart.path`. При активации и изменениях
`~/.config/autostart/FlClashX.desktop` одноразовая пользовательская служба
заменяет путь к бинарнику из Nix Store или старой установки в `/opt`
на `Exec=/run/current-system/sw/bin/flclashx`. Служба проверяет только
значение `Exec` в секции `[Desktop Entry]`. Порядок и значения других полей
могут меняться. Команды с аргументами, дополнительные действия, записи
с повторяющимся ключом `Exec` и символьные ссылки остаются без изменений.
Отсутствующий файл служба не создаёт. «Тихий запуск» и «Автовключение»
по-прежнему обрабатывает клиент.

Если автозапуск включён в клиенте или подписке, после переключения системы
проверьте состояние наблюдения и команду запуска от имени выбранного пользователя.

```bash
systemctl --user is-active flclashx-autostart.path
grep '^Exec=' ~/.config/autostart/FlClashX.desktop
journalctl --user -b -u flclashx-autostart.service
```

Для обычного запуска через XDG нужен новый графический сеанс. Если при
первом входе systemd уже пропустил старую запись до её исправления,
выполните `systemctl --user daemon-reload` и войдите в сеанс заново.

## Как работает TUN

GUI работает с правами пользователя. Helper работает от root и принимает
запросы через `/run/flclashx/helper.sock` от одного выбранного UID. Он сверяет
SHA-256 ядра с хешем, встроенным в Helper, и запускает проверенный
`FlClashCore` с правами для настройки TUN. Все три бинарника и
`manifest.json` находятся рядом в одном пакете. Установка в `/opt` и setuid
для версии 0.5.12 не нужны.

- Модуль добавляет `tunInterface` в доверенные интерфейсы firewall. Входящий
  трафик с этого устройства разрешён. Глобальный reverse-path filtering сохраняется.
- Для запуска используйте `flclashx`. Отдельный `nix run` не активирует
  службу. При предложении установить Helper из GUI отмените запрос и проверьте
  `journalctl -b -u flclashx-helper`. Запускать Helper с аргументом
  `install` вручную не требуется.
- Для переопределения сборки есть `programs.flclashx.package`. GUI и служба
  должны использовать один комплект. Обновляйте их одновременно через Nix.

## Обновление и проверки

Версия приложения и хеш файла закреплены в [package.nix](package.nix).
В конфигурации NixOS команда `nix flake update flclashx` обновляет ревизию
этого репозитория. Сверьте изменения в `flake.lock` перед применением.

Для разработки выполните `nix build` и `nix flake check --no-write-lock-file -L`.
Полная проверка требует KVM. Она проверяет состав пакета, целостность ядра,
опции модуля, исправление автозапуска, доступ к Helper, управление TUN
и графический запуск в NixOS VM.
Проверка с личным профилем и драйвером GPU остаётся за целевой машиной.

Сторонняя интеграция для NixOS. Исходный проект —
[flclashx/FlClashX](https://github.com/flclashx/FlClashX), лицензия приложения GPL-3.0-only.
