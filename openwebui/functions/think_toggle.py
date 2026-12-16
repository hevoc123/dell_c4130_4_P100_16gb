"""
title: Размышления
author: dell_c4130_4_P100_16gb
version: 0.1.0
description: Кнопка «Размышления» в поле ввода. Включена — модель сначала рассуждает (thinking), выключена — отвечает сразу. Для моделей Qwen3.x на llama-server (chat_template_kwargs.enable_thinking; по умолчанию на сервере reasoning = off).
"""

from typing import Optional

from pydantic import BaseModel


class Filter:
    class Valves(BaseModel):
        pass

    def __init__(self):
        self.valves = self.Valves()
        # кнопка-переключатель в поле ввода чата
        self.toggle = True
        self.icon = "data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0ibm9uZSIgc3Ryb2tlPSJjdXJyZW50Q29sb3IiIHN0cm9rZS13aWR0aD0iMiIgc3Ryb2tlLWxpbmVjYXA9InJvdW5kIiBzdHJva2UtbGluZWpvaW49InJvdW5kIj48cGF0aCBkPSJNOSAxOGg2Ii8+PHBhdGggZD0iTTEwIDIyaDQiLz48cGF0aCBkPSJNMTIgMmE3IDcgMCAwIDAtNCAxMi43Yy42LjUgMSAxLjMgMSAyLjFWMThoNnYtMS4yYzAtLjguNC0xLjYgMS0yLjFBNyA3IDAgMCAwIDEyIDJ6Ii8+PC9zdmc+"

    def inlet(self, body: dict, __user__: Optional[dict] = None) -> dict:
        # Фильтр вызывается только когда кнопка включена.
        # Когда выключена — действует значение по умолчанию из config/models.ini
        # (у наших моделей рассуждения по умолчанию выключены).
        body.pop("reasoning_effort", None)
        kwargs = body.get("chat_template_kwargs") or {}
        kwargs["enable_thinking"] = True
        body["chat_template_kwargs"] = kwargs
        return body
