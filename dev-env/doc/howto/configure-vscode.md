# Настройка VS Code

> Черновик будущей инструкции. Сейчас согласуются требования; файлы среды ещё не созданы. Примеры команд приведены для последующего обсуждения, а не для запуска текущего workspace.

Сначала создайте `.venv` по [инструкции первого запуска](../guides/first-run-windows.md).

## 1. Выберите Python проекта

1. Откройте папку проекта через **File → Open Folder**.
2. Установите разрешённое компанией расширение **Python** от Microsoft.
3. Нажмите **Ctrl+Shift+P → Python: Select Interpreter**.
4. Выберите `.venv` текущего проекта. Если её нет в списке, используйте **Enter interpreter path** и укажите `.venv\Scripts\python.exe`.

Выбранный Python используется для запуска и, по умолчанию, отладки; см. [инструкцию Microsoft](https://code.visualstudio.com/docs/python/environments).

## 2. Проверьте запуск

Откройте новый терминал и выполните:

```powershell
.\.venv\Scripts\python.exe -c "import sys; print(sys.executable)"
```

Проверьте тот же путь в своём скрипте, запущенном через **Python: Run Python File in Terminal**, и при отладке. Если в `.vscode/launch.json` указан другой `python`, исправьте его на интерпретатор проекта.

Для notebook отдельно выберите kernel этой же среды; см. [Jupyter](use-jupyter.md). Новые зависимости [добавляйте через uv и PR](propose-dependency.md).

## 3. Lead dev

Инструкция открытия проекта в devcontainer будет подготовлена после согласования требований и создания Dockerfile.
