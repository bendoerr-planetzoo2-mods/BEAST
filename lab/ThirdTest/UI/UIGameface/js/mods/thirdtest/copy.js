// The "Copy BEAST log" button, bottom right. The result shows on the button for a few seconds.
export function addCopyButton(where) {
    const b = document.createElement('div');
    b.className = 'ThirdTest_copy';
    b.textContent = 'Copy BEAST log';
    b.addEventListener('click', () => engine.trigger('ThirdTest_CopyLog', where));
    let reset = null;
    engine.on('ThirdTest_CopyResult', text => {
        b.textContent = String(text);
        clearTimeout(reset);
        reset = setTimeout(() => { b.textContent = 'Copy BEAST log'; }, 4000);
    });
    document.body.appendChild(b);
}
