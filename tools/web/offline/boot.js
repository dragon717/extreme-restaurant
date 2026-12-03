// Emscripten embeds game.zip in the engine's virtual filesystem at link time.
(async function startGame() {
    const status = document.getElementById("status");
    const canvas = document.getElementById("canvas");
    function showStatus(message) {
        if (!status.isConnected) document.body.appendChild(status);
        status.textContent = message;
    }
    try {
        // Probe a separate canvas so Godot can choose its own WebGL attributes.
        const gl = document.createElement("canvas").getContext("webgl2");
        if (!gl) {
            showStatus("当前浏览器无法开启 WebGL 2。请开启硬件加速，或用支持 WebGL 2 的浏览器打开峡谷餐厅。");
            return;
        }
        gl.getExtension("WEBGL_lose_context")?.loseContext();
        await new Promise((resolve, reject) => {
            const script = document.createElement("script");
            script.src = "engine.js";
            script.onload = resolve;
            script.onerror = () => reject(new Error("游戏引擎文件加载失败，请重新打开。"));
            document.head.appendChild(script);
        });
        const engine = await Godot({
            thisProgram: "index",
            locateFile: (name) => name.replace(/^godot\./, "index."),
            onAbort: () => showStatus("峡谷餐厅运行中断，请重新打开游戏。")
        });
        await engine.initFS(["/userfs"]);
        engine.initConfig({
            canvas,
            canvasResizePolicy: 2,
            locale: (navigator.language || "zh-CN").replace("-", "_"),
            focusCanvas: true,
            persistentDrops: false,
            virtualKeyboard: true,
            godotPoolSize: 0,
            onExit: (code) => {
                showStatus(code ? "峡谷餐厅运行中断，请重新打开游戏。" : "本次营业已结束。");
            }
        });
        status.remove();
        engine.callMain(["--main-pack", "/game.zip", "--", "--ten-heroes"]);
    } catch (error) {
        console.error(error);
        showStatus("峡谷餐厅未能启动。" + (error.message || String(error)));
    }
}());
