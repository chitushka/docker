# PHP 8.5-FPM для разработки

Образ Linux **amd64** содержит PHP 8.5.13 CLI/FPM, Composer 2, SSH-клиент, Xdebug 3.5.3 и модули из запроса,
а также ваш mqseries. APC заменён на APCu + OPcache. libsmbclient — системная
библиотека расширения smbclient, отдельной строки libsmbclient в `php -m` нет.

## Сборка

Из корня репозитория в PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File php/prepare-php85.ps1
docker build --platform linux/amd64 -f php/Dockerfile.php8.5-fpm -t chitushka/php:8.5-fpm php
```

Скрипт копирует текущие рабочие файлы, включая незакоммиченные, из:

- `D:\workspace\CLionProjects\mqseries\mqseries-0.15.0`
- `D:\workspace\CLionProjects\php-artemis`
- `D:\workspace\CLionProjects\php-leptonica`

Oracle Basic/SDK 21.11 берутся из `php/oracle`, IBM MQ Client Redist 10.0.0.5 —
из `C:\Users\User\Downloads`. Пути можно переопределить параметрами
`-MqseriesSource`, `-ArtemisSource`, `-LeptonicaSource`, `-OracleSdk`, `-IbmMqSdk`.
Скрипт пересоздаёт только `.build/php85`; после изменения расширений запустите
подготовку повторно. SDK и снимки исходников не добавляются в Git.

Для сборки на Linux перенесите каталог `php` вместе с подготовленным `.build/php85`.
Windows-пути Dockerfile не использует. Нужен Docker с BuildKit и доступ к Debian,
Microsoft, PECL и GitHub. Базовый PHP закреплён digest; версии сторонних модулей
заданы ARG. Системные пакеты получают актуальные обновления из репозиториев,
поэтому повторная сборка не гарантирует идентичный бинарный результат.

Если Docker Hub загружает слои медленно, проверен вариант с Google Mirror
того же официального amd64-манифеста:

```sh
docker build --platform linux/amd64 --build-arg PHP_IMAGE=mirror.gcr.io/library/php@sha256:0920faa64802ebb6b8988d1d992396bc1cff4c10c5ff719813662a728ce64d31 -f php/Dockerfile.php8.5-fpm -t chitushka/php:8.5-fpm php
```

Для igbinary используется официальный PECL 3.2.17RC1: стабильный 3.2.16
не собирается с заголовками PHP 8.5 (удалён `php_smart_string.h`).

Использованы Oracle Instant Client Basic + SDK (SDK только при сборке), IBM MQ
Redistributable Client с GSKit, Microsoft ODBC Driver 18. Установка последнего
принимает его EULA (`ACCEPT_EULA=Y`); лицензионные файлы клиентов сохраняются
в образе. SQLSRV/PDO_SQLSRV собираются из официального тега Microsoft v5.14.0.

## Запуск приложения

Внешнему серверу SDK и исходники расширений не нужны. PHP-FPM слушает FastCGI
на порту 9000; HTTP обслуживает Nginx или другой веб-сервер.
Пример `compose.yaml` рядом с приложением:

```yaml
services:
  php:
    image: chitushka/php:8.5-fpm
    volumes:
      - .:/var/www/html
    networks: [app]
  nginx:
    image: nginx:stable
    ports: ['8080:80']
    volumes:
      - .:/var/www/html:ro
      - ./nginx.conf:/etc/nginx/conf.d/default.conf:ro
    networks: [app]
networks:
  app:
```

`nginx.conf` для приложения с точкой входа `public/index.php`:

```nginx
server {
    listen 80;
    root /var/www/html/public;
    index index.php;
    location / { try_files $uri $uri/ /index.php?$query_string; }
    location ~ \.php$ {
        try_files $uri =404;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_pass php:9000;
    }
}
```

```sh
docker compose up -d
docker compose exec php composer install
docker compose exec php php -m
```

Используется `php.ini-development`: ошибки видны разработчику, FFI разрешён,
APCu включён в CLI, OPcache проверяет изменения при каждом запросе. Часовой пояс
Europe/Moscow. Дополнительные настройки монтируйте отдельным INI-файлом в
`/usr/local/etc/php/conf.d/`. Рабочий каталог — `/var/www/html`, FPM workers —
`www-data`. Права на запись в файлы приложения настройте под пользователя workers.
IBM MQ работает как клиент через `mqic`; брокер в образ не включён.
Qpid Proton 0.40.0 собирается из официального архива с SHA512-проверкой:
Debian-пакет Proton не предоставляет раздельные core/proactor, требуемые Artemis.
Параметры подключения, сертификаты и пароли задаются приложением/окружением.

## Composer и SSH

В финальном образе установлен `openssh-client`: Composer может получать
Git-зависимости по SSH. Проверка инструментов:

```sh
docker compose exec php ssh -V
docker compose exec php git --version
docker compose exec php composer --version
docker compose exec -e XDEBUG_MODE=off php composer update
```

После пересборки пересоздайте существующий контейнер, чтобы он использовал новый
образ: `docker compose up -d --force-recreate php`.

Для приватного репозитория подключите SSH-агент либо отдельный ключ и доверенный
`known_hosts` при запуске. Они должны быть доступны пользователю, запускающему
Composer. Приватный ключ должен иметь корректные Linux-права (обычно `0600`).
Проверка ключа сервера остаётся включённой; ключи доступа в образ не включаются.

Например, для Linux с уже работающим SSH-агентом дополните сервис `php`:

```yaml
    environment:
      SSH_AUTH_SOCK: /ssh-agent
    volumes:
      - .:/var/www/html
      - ${SSH_AUTH_SOCK}:/ssh-agent
      - ${HOME}/.ssh/known_hosts:/root/.ssh/known_hosts:ro
```

Это пример для Composer от root. При другом пользователе укажите его путь к
`known_hosts`. В Docker Desktop способ передачи агента зависит от платформы.
Файл `known_hosts` на хосте должен уже содержать проверенный ключ Git-сервера.
Доступ можно проверить командой `git ls-remote <SSH-URL-репозитория>` из контейнера.

## Xdebug

Xdebug 3.5.3 установлен через PECL отдельной стадией сборки. Он подключён как
Zend-расширение после OPcache. По умолчанию: `xdebug.mode=develop,debug`,
`xdebug.start_with_request=trigger`, адрес IDE `host.docker.internal`, порт `9003`.
Автоопределение адреса клиента выключено, JIT отключён.

Для HTTP-запроса передайте параметр или cookie `XDEBUG_TRIGGER=1`; для CLI:

```sh
docker compose exec -e XDEBUG_TRIGGER=1 php php script.php
```

В IDE включите приём отладочных соединений на порту 9003 и сопоставьте каталог
приложения с `/var/www/html` в контейнере. Соединение устанавливает Xdebug к IDE;
публиковать порт 9003 у PHP-контейнера не требуется. Без триггера пошаговая
отладка не подключается к IDE.

Docker Desktop предоставляет имя `host.docker.internal`. На Linux добавьте в
сервис `php`:

```yaml
    extra_hosts:
      - 'host.docker.internal:host-gateway'
```

Если IDE находится на другой машине, задайте доступный из контейнера адрес
через `XDEBUG_CONFIG`, например:

```yaml
    environment:
      XDEBUG_CONFIG: 'client_host=192.168.1.10 client_port=9003'
```

Для полного отключения режимов Xdebug задайте `XDEBUG_MODE=off` при запуске
контейнера, либо для отдельной CLI-команды через `docker compose exec -e`, как
в примере Composer выше. Изменение окружения сервиса FPM требует пересоздания
контейнера. Другие режимы, например `coverage`, включаются через `XDEBUG_MODE`.

## Проверки

```sh
docker run --rm chitushka/php:8.5-fpm php /usr/local/share/php85/check.php
docker run --rm chitushka/php:8.5-fpm php-fpm --test
powershell -NoProfile -ExecutionPolicy Bypass -File php/verify-php85.ps1
docker build --platform linux/amd64 --target test -f php/Dockerfile.php8.5-fpm -t php85-tests php
```

Target `test` запускает PHPT mqseries, Artemis, Leptonica и XML-RPC на исходном
builder без Xdebug; сетевые тесты
без настроенных сервисов пропускаются. Проверка готового образа проверяет весь
состав модулей и PDO-драйверов, SQLite, igbinary, APCu, FFI, GD, Leptonica и XML-RPC.
Отсутствующие модули и библиотеки останавливают сборку.
Скрипт `verify-php85.ps1` проверяет CLI в обычном режиме и с `XDEBUG_MODE=off`,
а затем реальный FastCGI-запрос FPM. Xdebug обязателен в списке модулей;
результат проверки содержит его версию. Наличие SSH, Git и Composer проверяется
в финальном образе после удаления инструментов сборки.

Проверенный PHPT-прогон: mqseries — 2 успешно / 10 пропущено, Artemis —
38 / 22, Leptonica — 51 / 0, XML-RPC — 33 / 2. Всего 124 успешно,
34 пропущено, ошибок нет. Для Artemis подготавливаются локальный C peer и
TLS-фикстуры; внешний брокер для этих локальных проверок не требуется.

Подключения к Oracle, SQL Server, Firebird, PostgreSQL, MySQL, Redis, LDAP, SMB,
IBM MQ и Artemis проверяются отдельно на тестовых сервисах. Для PHPT брокеров
задавайте переменные по документации соответствующего проекта; используйте
выделенные тестовые очереди, поскольку такие тесты отправляют и получают сообщения.

## Перенос образа

```sh
docker save -o php85-fpm.tar chitushka/php:8.5-fpm
# На другом Linux x86_64 сервере:
docker load -i php85-fpm.tar
```

Либо отправьте образ в свой registry с `docker push`, затем загрузите на сервер
через `docker pull`. Публикация образа этой сборкой не выполняется.
