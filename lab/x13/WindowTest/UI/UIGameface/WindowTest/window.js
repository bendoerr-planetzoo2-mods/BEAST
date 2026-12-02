// WindowTest: the X13 test window (BEAST phase 0, sessions S7 and S7b; docs/experiments S7, S7b).
//
// Scales itself: 1rem = 10 px on a 1080-pixel-high screen, more on a taller one (spec 2.59: a
// full-screen view's page is laid out at the screen's size).
// Tells the pack's Lua what reaches this page:
//   WindowTest_Event "hello\t<details>"         page running (sent until Lua answers)
//                    "click"                     the Click me button
//                    "focus\t1" / "focus\t0"     the text box got / lost the keyboard focus
//                    "text\t<value>"             Enter in the text box
//                    "over\t1" / "over\t0"       the mouse entered / left the panel
//                    "outside"                   a mouse button went down on the see-through part
//                    "hide"                      the Hide button
// Lua answers WindowTest_Show "place\tseconds\tview number" each time the window opens.
// The view's ready callbacks run on every OnReady (spec 2.58); the pack's Lua listens once per view,
// so repeating OnReady here (in case one is missed) is safe.
(function () {
    'use strict';

    var answered = false;
    var hideAt = 0;
    var clicks = 0;
    var over = false;

    function $(id) {
        return document.getElementById(id);
    }

    function send(kind, detail) {
        try {
            if (typeof engine === 'undefined' || typeof engine.trigger !== 'function') return false;
            var text = detail === undefined ? kind : kind + '\t' + String(detail).replace(/[\t\r\n]/g, ' ').slice(0, 80);
            engine.trigger('WindowTest_Event', text);
            return true;
        } catch (e) {
            return false;
        }
    }

    function rootPx() {
        return Math.max(6, Math.round(window.innerHeight / 108 * 10) / 10);
    }

    function scale() {
        document.documentElement.style.fontSize = rootPx() + 'px';
    }

    function details() {
        return window.innerWidth + 'x' + window.innerHeight + ' CSS px; 1rem = ' + rootPx() + ' px';
    }

    function inPanel(node) {
        var panel = $('panel');
        while (node) {
            if (node === panel) return true;
            node = node.parentNode;
        }
        return false;
    }

    function tickCountdown() {
        if (!hideAt) return;
        var left = Math.max(0, Math.round((hideAt - Date.now()) / 1000));
        $('countdown').textContent = 'Closes by itself in ' + left + ' s';
    }

    function wire() {
        scale();
        window.addEventListener('resize', scale);
        $('clickme').addEventListener('click', function (e) {
            e.stopPropagation();
            clicks += 1;
            $('clicks').textContent = clicks + (clicks === 1 ? ' click' : ' clicks');
            send('click');
        });
        $('hide').addEventListener('click', function (e) {
            e.stopPropagation();
            send('hide');
        });
        var box = $('box');
        box.addEventListener('focus', function () { send('focus', 1); });
        box.addEventListener('blur', function () { send('focus', 0); });
        box.addEventListener('keydown', function (e) {
            if (e.keyCode === 13 || e.key === 'Enter') {
                send('text', box.value);
                $('sent').textContent = 'Sent: "' + box.value + '"';
            }
        });
        document.addEventListener('mousemove', function (e) {
            var now = inPanel(e.target);
            if (now !== over) {
                over = now;
                send('over', now ? 1 : 0);
            }
        });
        document.addEventListener('mousedown', function (e) {
            if (!inPanel(e.target)) send('outside');
        });
        setInterval(tickCountdown, 500);
    }

    function start() {
        engine.on('WindowTest_Show', function (text) {
            answered = true;
            var parts = String(text).split('\t');
            $('title').textContent = 'BEAST X13 test window #' + (parts[2] || '?');
            $('where').textContent = 'Opened on the ' + (parts[0] || '?') + ' screen. ' + details() + '.';
            hideAt = Date.now() + (Number(parts[1]) || 60) * 1000;
            tickCountdown();
        });
        var sent = 0;
        var timer = setInterval(function () {
            engine.trigger('OnReady');
            if (!answered) send('hello', details());
            sent += 1;
            if (sent >= 20) clearInterval(timer);
        }, 250);
    }

    wire();
    if (typeof engine !== 'undefined' && engine.whenReady) {
        engine.whenReady.then(start);
    }
})();
