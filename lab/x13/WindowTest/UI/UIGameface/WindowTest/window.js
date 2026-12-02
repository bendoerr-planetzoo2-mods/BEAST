// WindowTest: the X13 test window (BEAST phase 0, session S7; docs/experiments S7).
//
// Tells the pack's Lua what reaches this page, so the session can see whether a mod's own view
// gets the mouse and the keyboard:
//   WindowTest_Event "hello\t<width>x<height>"   page running (sent until Lua answers)
//                    "click"                     the Click me button
//                    "focus\t1" / "focus\t0"     the text box got / lost the keyboard focus
//                    "key"                       a key went down in the text box
//                    "text\t<value>"             Enter in the text box
//                    "over\t1" / "over\t0"       the mouse entered / left the panel
//                    "outside"                   a mouse button went down on the see-through part
//                    "hide"                      the Hide button
// Lua answers WindowTest_Show "label\tplace\tseconds" each time the window opens.
// The game fires the view's ready callback when this page sends OnReady (ui2.viewwrapper.lua),
// so it is repeated for five seconds in case one is missed.
(function () {
    'use strict';

    var SMALL_BELOW = 900;   // a view narrower than this is the small window, filled by the panel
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
            var text = detail === undefined ? kind : kind + '\t' + String(detail).replace(/[\t\r\n]/g, ' ').slice(0, 60);
            engine.trigger('WindowTest_Event', text);
            return true;
        } catch (e) {
            return false;
        }
    }

    function size() {
        return window.innerWidth + 'x' + window.innerHeight;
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
        if (window.innerWidth < SMALL_BELOW) document.body.className = 'small';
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
            send('key');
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
            $('title').textContent = 'BEAST X13 test window (' + (parts[0] || '?') + ')';
            $('where').textContent = 'Opened on the ' + (parts[1] || '?') + ' screen. View ' + size() + '.';
            hideAt = Date.now() + (Number(parts[2]) || 60) * 1000;
            tickCountdown();
        });
        var sent = 0;
        var timer = setInterval(function () {
            engine.trigger('OnReady');
            if (!answered) send('hello', size());
            sent += 1;
            if (sent >= 20) clearInterval(timer);
        }, 250);
    }

    wire();
    if (typeof engine !== 'undefined' && engine.whenReady) {
        engine.whenReady.then(start);
    }
})();
