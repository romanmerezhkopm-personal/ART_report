# ART-отчёт по времени — установка и запуск

Скилл Claude Code `/weekly_ART_report` строит HTML-отчёт по затраченному времени ART-отдела за месяц:
часы из Asana (`time_tracking_entries`) по проектам портфеля ART, с разбивкой по направлениям, проектам и
сотрудникам. Что и как считается — `.claude/skills/weekly_ART_report/SKILL.md` и `CONTEXT.md`.

**Все решения по отчёту принимает тот, кто его запускает:** кого исключить или вернуть, куда отнести новый
проект портфеля, когда пересобирать, что и куда публиковать. Скилл ни к кому за разрешением не отправляет.

## Что нужно

- Windows 10/11 с Windows PowerShell 5.1 (входит в систему) и Git for Windows.
- Claude Code.
- Доступ в Asana к портфелю ART и четырём командам: Art Team, Motion Design, GameDev - ALL Team,
  Fullstack Developers. Без него проверка установки (шаг 4) упадёт с ошибкой 403/404.
- Свой аккаунт GitHub — для своего репозитория и публикации отчёта на GitHub Pages.

## Установка

**1. Две папки рядом.** Распакуй архив так, чтобы `ART_report` и `guardrails` лежали в одной папке:

```
<папка>\ART_report\     отчёт и скилл
<папка>\guardrails\     общий модуль повторов запросов к Asana (asana_http.ps1)
```

Скрипты ищут `guardrails` рядом с `ART_report`, имя родительской папки любое.

**2. Разрешить запуск скриптов** (один раз, в PowerShell):

```powershell
Get-ChildItem -Recurse "<папка>" | Unblock-File                # снять пометку «скачано из интернета»
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned           # свои скрипты запускаются, чужие неподписанные - нет
```

Источник: документация Microsoft (`about_Execution_Policies`, `Unblock-File`). Без первой строки скрипты из
архива блокируются даже при RemoteSigned.

**3. Свой токен Asana.** В Asana: аватар → Settings → вкладка Apps → View developer console → Personal access
tokens → Create new token (источник: документация Asana; названия пунктов могут немного отличаться).
Токен — одной строкой в файл `<папка>\ART_report\asana_pat.txt`. Он даёт доступ ко всему, что видишь ты в
Asana: никому не пересылать. В git файл не попадает (`.gitignore`).

**4. Проверка установки** — ничего не пишет, ~10 секунд:

```powershell
powershell -ExecutionPolicy Bypass -File "<папка>\ART_report\run_art_report.ps1" -CheckSetup
```

Должно закончиться строкой `Setup OK`. Выше — чей токен (`Asana user: ...`), обход портфеля ART
(`ART portfolio: 18 projects` или около того), состав команд. Если нет:

| Сообщение | Что сделать |
|---|---|
| `Shared engine not found` | папка `guardrails` не рядом с `ART_report` — шаг 1 |
| `Asana token not found` / `token file is empty` | шаг 3 |
| `401` | токен неверный или отозван — создать новый |
| `403` / `404` на портфеле или команде | у твоего аккаунта Asana нет доступа к портфелю ART или к одной из команд |
| `running scripts is disabled` | шаг 2 |

**5. Свой репозиторий на GitHub.** Отчёты публикуются только в твой собственный репозиторий.

1. На GitHub: New repository → имя, например `ART_report` → без README и .gitignore → Create
   (источник: документация GitHub).
2. В PowerShell:

```powershell
cd "<папка>\ART_report"
git init -b main
git add .
git commit -m "ART report: initial copy"
git remote add origin https://github.com/<твой-аккаунт>/<имя-репозитория>.git
git push -u origin main
```

3. GitHub Pages: репозиторий → Settings → Pages → Build and deployment → Source: Deploy from a branch →
   Branch: `main`, папка `/ (root)` → Save (источник: документация GitHub). Отчёт будет по адресу
   `https://<твой-аккаунт>.github.io/<имя-репозитория>/ART_report_<YYYY-MM>.html`.

В отчёте имена сотрудников и их часы. Публичный репозиторий = публичный отчёт. Pages для приватного
репозитория доступен только на платном тарифе GitHub (источник: документация GitHub).

**6. Claude Code.** Открыть папку `<папка>\ART_report` в Claude Code (в VS Code: File → Open Folder; в
терминале: `claude` из этой папки). Скилл подхватывается из `.claude/skills` открытой папки (источник:
документация Claude Code). Проверка: набрать `/weekly_ART_report` — скилл есть в списке.

## Запуск

В Claude Code: `/weekly_ART_report 2026-12` или «сделай ART-отчёт за декабрь 2026». Прогон занимает
~35 минут, идёт в фоне; ноутбук на это время не засыпает (это делает сам скилл). Результат —
`ART_report_<YYYY-MM>.html` в папке `ART_report`, после него обязательная проверка `check_art_run.ps1`
(скилл делает её сам). Опубликовать — сказать «запушь»: скилл покажет, в какой репозиторий уйдёт отчёт.

Отчёт за месяц лучше строить не раньше 2-3 числа следующего месяца: часть людей логирует время пачкой
после конца месяца (подробности — SKILL.md, «После генерации»).

## История месяцев

Разделы «Сравнение с предыдущим месяцем» и «Динамика по месяцам» строятся из файлов
`time_data_<YYYY-MM>.json` в папке `ART_report` — каждый прогон оставляет свой. Если такие файлы пришли с
архивом, они уже на месте. Если нет — в первом отчёте этих разделов не будет, сравнение появится со
второго месяца. В git эти файлы не попадают (`.gitignore`): в них имена и часы сотрудников.

## Тесты

```powershell
powershell -File test_art_exclusions.ps1 -OfflineOnly    # правила: кого и какие часы считать
powershell -File test_asana_http.ps1 -OfflineOnly        # повторы запросов и падение при сбое сети
```

Без `-OfflineOnly` добавляются живые проверки через твой токен.

## Обновления

Твоя копия независима: изменения в исходном репозитории к тебе сами не приходят, твои — туда не уходят.
