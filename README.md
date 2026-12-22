<p align="center">
  <img src="docs/banner.svg" alt="remnawave-node-setup — установщик ноды Remnawave: от чистого VPS до готовой ноды" width="100%">
</p>

<p align="center">
  <a href="https://github.com/3APA3A-3AHO3A/remnawave-node-setup/actions/workflows/ci.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/3APA3A-3AHO3A/remnawave-node-setup/ci.yml?branch=main&label=tests"></a>
  <a href="https://docs.rw"><img alt="Remnawave" src="https://img.shields.io/badge/Remnawave-node-0e8a9e"></a>
  <img alt="OS" src="https://img.shields.io/badge/Debian%20%7C%20Ubuntu-apt-e95420">
  <img alt="bash" src="https://img.shields.io/badge/bash-%D0%BE%D0%B4%D0%B8%D0%BD%20%D1%84%D0%B0%D0%B9%D0%BB-3fb950">
</p>

<p align="center">
  <a href="docs/ru/install.md">Установка</a> &nbsp;·&nbsp; <a href="docs/ru/README.md">Документация</a> &nbsp;·&nbsp; <a href="docs/ru/troubleshooting.md">Если не работает</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>

Скрипт готовит чистый сервер к работе нодой панели [Remnawave](https://docs.rw): ставит контейнер ноды, закрывает лишний доступ, получает сертификат для сайта и настраивает уведомления. После установки он остаётся при ноде: проверяет её, чинит типовые поломки и обновляет части по одной.

<p align="center">
  <img src="docs/demo.svg" alt="Экран перед началом установки: нода, сайт, сертификат, вход по SSH, порты и дополнения" width="100%">
</p>

## Возможности

- **Понятная установка.** Пять шагов с пояснениями, затем экран со всем, что будет сделано. До вашего «да» настройки сервера не меняются.
- **Защита сервера.** Вход только по SSH-ключу, фаервол, fail2ban, обновления безопасности, фильтр сетей сканеров.
- **Сертификат на выбор.** Let's Encrypt на самой ноде, один сертификат с панели на все ноды или ваш файл.
- **Только нужное.** Базовый набор ставит ноду и защиту. WARP, Psiphon, geo-базы и другое ядро Xray включаются отдельно.
- **Диагностика и починка.** Проверка ничего не меняет, починка сначала показывает план.
- **Уведомления в Telegram.** Нода упала или поднялась, сервер перезагрузился, кто-то вошёл по SSH.
- **Установка без вопросов.** Файл ответов настраивает несколько нод одинаково.

## Быстрый старт

Нужны:

- чистый сервер с Debian или Ubuntu, от 5 ГБ свободного места;
- работающая панель Remnawave и `SECRET_KEY` ноды (в панели: Nodes → создать ноду);
- домен, который указывает на IP сервера;
- публичный SSH-ключ: после установки вход по паролю закрыт.

На сервере:

```bash
curl -fsSL https://raw.githubusercontent.com/3APA3A-3AHO3A/remnawave-node-setup/main/setup.sh -o setup.sh
sudo bash setup.sh
```

Выберите «Установить ноду» и ответьте на вопросы. Если не знаете, что выбрать, жмите Enter. В конце скрипт покажет команду входа на сервер и что осталось сделать в панели.

> Установка рассчитана на чистый сервер: она заменяет правила ufw, меняет порт SSH и заканчивается перезагрузкой. Рабочую ноду обновляйте через меню по одной части.

## Документация

| Страница | О чём |
|---|---|
| [Установка](docs/ru/install.md) | Все шаги, файл ответов, что сделать в панели |
| [Что ставится и зачем](docs/ru/components.md) | Каждая часть: для чего нужна, где лежит, как выключить |
| [Сайт и сертификат](docs/ru/certificate.md) | Let's Encrypt, сертификат с панели, свой файл |
| [Параметры](docs/ru/configuration.md) | Все строки файла ответов |
| [Меню, диагностика и починка](docs/ru/menu.md) | Что делает каждый пункт |
| [Фильтр сетей](docs/ru/network-filter.md) | Что отбрасывается, исключения, журнал |
| [Ядро Xray](docs/ru/xray-core.md) | Ядро из образа или отдельная сборка, откат |
| [Обновление](docs/ru/update.md) | Нода, скрипт, система |
| [Если не работает](docs/ru/troubleshooting.md) | Частые проблемы |
| [Разработка](docs/ru/development.md) | Модули, сборка, тесты |

Лицензия: [MIT](LICENSE).
