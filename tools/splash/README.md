# 시작 그림(boot splash)

`assets/ui/splash/splash.png` 은 엔진이 켜지는 동안(윈도우판, 웹 엔진 시작 직후) 보이는 그림이다.
고도 기본 로고를 쓰지 않으려고 `project.godot` 의 `application/boot_splash/image` 에 이 그림을 넣었다.
웹 내보내기의 `index.png` 도 이 그림이 된다(웹 첫 화면은 `web/shell.html` 의 로딩 카드가 덮는다).

그림은 웹 로딩 카드와 같은 모양(크라프트지 #D4B587, 종이 카드, Gaegu Bold 제목, 새싹 여덟 개)으로 Pillow 로 그렸다.
