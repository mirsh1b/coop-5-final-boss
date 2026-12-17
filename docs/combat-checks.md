# Проверка боя и моделей

Команды ниже запускаются в исходном проекте Godot 4.8. Для файла EXE используется обычный сетевой вход игры; тестовые сцены в релиз не входят.

```sh
godot4 --headless --path . --editor --import
godot4 --headless --path . --fixed-fps 60 --script tests/combat_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_kit_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_assist_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_transport_contract.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_enemy_contract.gd -- --require-enemy --require-periodic
godot4 --headless --path . --fixed-fps 60 --script tests/combat_arena_contract.gd -- --require-maps
godot4 --headless --path . --fixed-fps 60 --script tests/combat_summon_art_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_fx_reuse_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_label_clarity_smoke.gd
godot4 --headless --path . --fixed-fps 60 --script tests/combat_rig_smoke.gd -- --require-assets --all-heroes --require-apex
python3 tests/test_entry_battle.py
```

Тесты боевого мира проверяют обычные атаки, способности, переходы фаз, воскрешение, совместные действия, мост к улучшениям и снимки состояния с потерянными пакетами. Проверка моделей использует настоящие импортированные скелеты: бег повторяется, опорная нога не должна уезжать вместе с телом, замах совпадает с моментом урона, а камера отдаляется при росте. Проверка входа открывает две разные копии приложения в локальной сети. Headless-проверка не заменяет проверку EXE на компьютерах игроков.

## Инварианты

- Хост хранит здоровье, движение, противников, уничтожаемые объекты и результаты. Клиент передаёт направление и счётчики нажатий; визуальная коррекция камеры и фигуры не влияет на радиус удара, коллизии или воскрешение.
- Если напарник отключился, непрерывное действие прерывается, игровой таймер останавливается. Первый пакет вернувшегося места устанавливает состояние счётчиков, не превращая старые нажатия в атаки.
- Модель смотрит вдоль +Z, ось Y вверх, опора на Y=0. Игровое тело перемещает движок; анимации не смещают корень. Удар использует реальные метки в `assets/actors/animation_timing.json`, а `idle`, `walk` и `run` повторяются. Загружаются формы только выбранных героев.
- Моментальный урон и фактические потери HP от эффектов попадают в одну ведомость, но один эффект не должен записывать уже учтённую потерю повторно. Добивание противника учитывается один раз.
- Между волнами очищаются старые снаряды и поля; пауза связи не сбрасывает перезарядку и не тратит усиления.
