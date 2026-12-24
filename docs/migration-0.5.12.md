# Переход с FlClashX 0.4.2 на 0.5.12

Исходная ревизия — `f5879e0`. В новой версии GUI, Helper и ядро запускаются
из одного пакета в Nix Store. Владелец Helper задаётся через
`programs.flclashx.user`. Это обязательное изменение при обновлении модуля.

## Порядок перехода

1. Добавьте владельца по [примеру подключения](../README.md#подключение).
   Соберите новую конфигурацию до остановки клиента. Сохраните исходное
   поколение системы и его `flake.lock` для возврата.
2. Выключите TUN, полностью закройте приложение и сохраните резервную копию
   `${XDG_DATA_HOME:-$HOME/.local/share}/com.follow.clashx` в приватном месте.
   Там находятся профили и настройки. [Первый запуск](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/common/migration.dart#L200-L272)
   может изменить их формат. Откат системы не восстанавливает домашний каталог.
3. Проверьте конфигурацию через `nixos-rebuild test`. Старый `ExecStop`
   удаляет управляемую установку в `/opt/FlClashX`. При ошибке проверьте
   журнал `flclashx-install` и маркер `.nix-package`. Сохраните сторонние
   установки и файлы, которые этот сервис не создавал.
4. Проверьте `systemctl is-active flclashx-helper` и наличие сокета
   `/run/flclashx/helper.sock`. Затем запустите `flclashx` от владельца,
   проверьте профили, имя TUN, DNS, правила маршрутизации и повторный запуск.
   На целевой машине также проверьте графический драйвер и трей.
5. Проверьте `systemctl --user is-active flclashx-autostart.path` от имени
   владельца. Если включён автозапуск клиента, в его пользовательской записи
   должен быть `Exec=/run/current-system/sw/bin/flclashx`. Если раньше клиент
   запускался только за счёт системной записи, включите автозапуск в GUI
   либо явно задайте `programs.flclashx.autostart = true;` для всех пользователей.
   Подробнее в [описании автозапуска](../README.md#автозапуск).
6. Если проверка не прошла, закройте клиент, вернитесь к предыдущей
   конфигурации и до запуска 0.4.2 восстановите данные из резервной копии.
   Сохраните изменённый каталог отдельно. Если проверка прошла, примените
   `nixos-rebuild switch` и проверьте автозапуск после перезагрузки.

## Что установлено при исследовании

[Релиз v0.5.12](https://github.com/flclashx/FlClashX/releases/tag/v0.5.12)
от 12.12.2026 содержит Mihomo 1.19.35. Последний стабильный релиз старой
ветки — 0.4.2. Уже в [0.5.0](https://github.com/flclashx/FlClashX/blob/v0.5.0/lib/common/system.dart#L157-L176)
обычная Linux-сборка при наличии systemd использует Helper. Промежуточный
переход на раннюю 0.5.x всё равно потребует смены схемы авторизации.

В [0.4.2](https://github.com/flclashx/FlClashX/blob/v0.4.2/lib/common/system.dart#L61-L82)
GUI проверял владельца и setuid соседнего ядра. Поэтому `flclashx-install`
копировал комплект в `/opt/FlClashX` и назначал ядру `root:root 4755`.
В [0.5.12](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/common/system.dart#L162-L187)
GUI проверяет готовность Helper. Путь с отдельной привилегированной копией
предназначен для других условий запуска, включая Linux без systemd.

| Проверенный параметр | Значение |
|---|---|
| [Файл релиза](https://github.com/flclashx/FlClashX/releases/download/v0.5.12/FlClashX-linux-amd64.deb) | `FlClashX-linux-amd64.deb`, 48 291 620 байт |
| SHA-256 файла для `fetchurl` | `sha256-9BXzHSx0icwavdlyHme7fE3uiVmqMzS2MBe0FVirIvw=` |
| SHA-256 того же файла в hex | `f415f31d2c7489cc1abdd9721e67bb7c4dee8959aa3334b63017b41558ab22fc` |
| `manifest.json` → `coreSha256` | `e89c440517585a9a8b8a0885854503af5e693efb7d1a476e69b09d8245ca7592` |
| Проверка на 26.11 | nixpkgs 26.11, `d33083e70a19ddc785e800fe616d5458c4651efb` |
| Проверка на 26.05 | nixpkgs 26.05, `c5c4a43b0e8056328ec4529f735cabdb8f1942bb` |

Файл скачан и сверен с [контрольной суммой GitHub](https://github.com/flclashx/FlClashX/releases/expanded_assets/v0.5.12).
Старые пути внутри архива для комплекта, иконки и desktop-файла подходят.
Библиотеке `libdartjni.so` требуется `libjvm.so`. Для неё хватает
`jre21_minimal` с путём `lib/server`. Пакет также включает `libsecret`.
`FlClashCore` статически скомпонован. Не меняйте его байты и не удаляйте
символы. [Helper сверяет хеш ядра перед запуском](https://github.com/flclashx/FlClashX/blob/v0.5.12/services/helper/src/service/hub.rs#L250-L344).
Проверка сборки после fixup сравнивает его с `manifest.json`.

Flutter загружает `librust_api.so` по имени через `dlopen`. Поэтому каталог
комплекта `share/flclashx/lib` должен присутствовать в RUNPATH самого движка
`libflutter_linux_gtk.so`. При ошибке загрузки GUI всё равно показывает окно.
В [main.dart](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/main.dart#L44-L78)
сервер команд запускается только после успешной инициализации. Тест в чистой
VM проверяет создание `core-cli.json` и загрузку комплектной библиотеки в
процесс GUI. Содержимое файла включает токен и не должно попадать в журналы.

## Параметры службы

Модуль воспроизводит [службу Linux](https://github.com/flclashx/FlClashX/blob/v0.5.12/services/helper/src/service/linux.rs#L148-L192).
NixOS создаёт unit и перезапускает службу при смене пакета.

| Параметр | Значение |
|---|---|
| `ExecStart` | `${cfg.package}/share/flclashx/FlClashXHelperService` |
| `User`, `Group` | root и основная группа выбранного пользователя |
| Окружение | `FLCLASH_HELPER_OWNER_UID` и `FLCLASH_HELPER_OWNER_GID` в виде чисел |
| `RuntimeDirectory`, режим | `flclashx`, `0755` |
| Сокет, режим | `/run/flclashx/helper.sock`, `0660`, создаёт Helper и проверяет UID клиента |
| Запуск | `Type=simple`, `wantedBy = [ "multi-user.target" ]` |
| Порядок | после `network-online.target`, `nftables.service`, `iptables.service` |
| Перезапуск | `on-failure`, 5 с, до 5 попыток за 60 с |

Для Helper и GUI нужен общий `/tmp`. Через него ядро подключается к
`/tmp/FlClashSocket_<число>.sock`. Параметр `PrivateTmp=true` нарушит связь.
[Проверка готовности в GUI](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/core/desktop/helper_client.dart#L162-L230)
сверяет HTTP 200, заголовок `x-flclashx-helper-protocol: 6` и точный путь к
Helper. Ответ 409 при запросе `/ping?coreSha256=<хеш>` требует проверки
совместимости манифеста и запущенной службы.

## Границы проверки

- [Модуль](../tests/module.nix) проверяется с включённым и выключенным
  клиентом, с другим именем TUN, в обоих режимах системного автозапуска
  и с некорректными владельцами.
- [NixOS VM](../tests/helper.nix) проверяет сокет, отказ для чужого UID из
  той же группы, ошибку для неверного хеша, запуск ядра, два цикла TUN с DNS-запросами,
  перезапуск Helper и отрисовку окна под Xvfb. [Пробный профиль](../tests/probe.py)
  не использует подписки и не меняет маршрут по умолчанию.
- Отдельно в VM с NixOS 26.05 дважды проверен переход с модуля `f5879e0`
  на новый и обратно через `switch-to-configuration test`. Установка
  в `/opt` исчезала при обновлении и восстанавливалась при откате.
- [Автозапуск](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/common/launch.dart)
  и [обработчик ссылок](https://github.com/flclashx/FlClashX/blob/v0.5.12/lib/common/protocol.dart#L106-L134)
  могут записать путь к реальному ELF в домашний каталог. Модуль исправляет
  только штатную запись автозапуска. [Тест в VM](../tests/autostart.sh)
  проверяет её при активации и изменениях. Обработчик ссылок остаётся
  под управлением клиента. Поставляемый desktop-файл вызывает `flclashx %u`.
  Переменная `APPIMAGE` меняет механизм TUN и должна оставаться незаданной.
