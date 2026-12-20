# Space Explorer 2D — инструкция для сборки APK с телефона

Это исходный проект игры на Godot 4.4. В проекте нет внешних платных ассетов: ракета, Земля, Луна, звёзды и интерфейс рисуются кодом.

## Что уже есть
- мобильный интерфейс: главное меню, сборщик, экран полёта;
- 9 процедурных деталей ракеты;
- сборка снизу вверх, удаление деталей, сохранение конструкции;
- физическая модель полёта: фиксированный шаг интегрирования, гравитация Земли и Луны по закону Ньютона, тяга, расход топлива, масса и поворот;
- отрисовка ракеты, Земли, Луны и звёзд;
- Android export preset и GitHub Actions workflow.

## Важно о текущей версии
Это ранняя игровая основа, а не готовый коммерческий симулятор. Атмосферное сопротивление, аэродинамика, корректная многокомпонентная ступенчатая схема, физика столкновений/посадки и точная лунная система координат требуют дальнейшей разработки и тестирования. Полётная модель сейчас упрощена: один основной корпус, ограниченная модель разделения ступеней и демонстрационная визуализация.

## Сборка APK только с телефона
1. Скачай ZIP проекта из этого чата и распакуй его на телефоне.
2. Создай аккаунт на https://github.com/ и новый репозиторий, например `SpaceExplorer2D`. Выбери **Public** или **Private**.
3. В репозитории нажми **Add file → Upload files**.
4. Загрузи содержимое папки `SpaceExplorer2D` (не сам ZIP): `project.godot`, `export_presets.cfg`, папки `scenes`, `scripts`, `.github`, `README_RU.md`.
   - Если мобильный сайт не показывает скрытую папку `.github`, включи отображение скрытых файлов в файловом менеджере или создай workflow вручную по инструкции ниже.
5. Нажми **Commit changes**.
6. Открой вкладку **Actions**. Если GitHub попросит разрешить Actions, нажми **I understand my workflows, go ahead and enable them**.
7. Выбери workflow **Build Android APK** → **Run workflow**.
8. Дождись зелёной галочки. Открой завершившийся запуск и скачай артефакт `SpaceExplorer2D-APK` внизу страницы.
9. Распакуй скачанный ZIP и установи APK. Android может попросить разрешить установку приложений из браузера/файлового менеджера.

## Если workflow не появился
Создай в репозитории файл `.github/workflows/android.yml` с таким содержимым:

```yaml
name: Build Android APK
on:
  workflow_dispatch:
  push:
    branches: [ main, master ]
jobs:
  build:
    runs-on: ubuntu-latest
    container:
      image: barichello/godot-ci:4.4.1
    steps:
      - uses: actions/checkout@v4
      - name: Import project
        run: godot --headless --editor --path . --quit
      - name: Build APK
        run: |
          mkdir -p build
          godot --headless --path . --export-debug "Android" build/SpaceExplorer2D.apk
      - uses: actions/upload-artifact@v4
        with:
          name: SpaceExplorer2D-APK
          path: build/SpaceExplorer2D.apk
          if-no-files-found: error
```

## Примечание по безопасности
Не загружай в публичный репозиторий личные ключи подписи Android, пароли или keystore. Для тестовой сборки используется debug-подпись.
