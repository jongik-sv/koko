# 한국어 · 영어 표 만들기

1. `python3 tools/i18n/extract.py tools/i18n/occ.json` — 코드의 한국어 글을 뽑는다 (주석·print 빼고)
2. occ.json 에서 열쇠 목록 keys_now.json 을 만든다 (`{"k": 글, "f": 파일}` 배열, 같은 글은 한 번)
3. 새 글은 en.json 에 영어를 더한다 (자리표시자 %d %s 등과 줄바꿈 \n 수를 그대로, 용어는 glossary.md)
4. `python3 tools/i18n/gen.py now` — scripts/core/loc_en.gd 를 만들고 빠진 열쇠·자리표시자 불일치를 알린다

## 번역 빠짐 점검 (영어 모드로 화면을 돌며 한글이 남은 글을 모은다)
- 메뉴: `Godot --headless --path . --audio-driver Dummy -s tools/i18n/audit_menu.gd -- --save-test=<저장 사본> --lang=en --loc-audit`
- 판 안: `AUDIT_WIN=1 Godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s tools/i18n/audit_game.gd -- --save-test=<저장 사본> --lang=en --loc-audit --class=mage --autoplay --god --stage=10 --diff=2 --ai=3`
- 출력: `[ui-ko]` 보이는 글에 한글이 남음 (파일 @장면), `[t-miss]` Loc.t 가 다 못 바꾼 글, 끝에 `[audit] … ui=0 tmiss=0` 이면 통과
