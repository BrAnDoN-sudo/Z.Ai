# Z.AI

## Entirely local, privacy focused.

Z.Ai runs quantized `.gguf` language models directly on your iPhone using `llama.cpp`—completely offline, with no cloud servers, accounts, or subscriptions required. 
No worrying about large companies logging, selling or screwing with your data.


## How to Use Z.Ai

### 1. Import a `.gguf` Model
1. Download a mobile-sized quantized `.gguf` model (typically **1B–3B parameters** with `Q4_K_M` or `Q4_0` quantization, keeping file sizes roughly under **2–2.5 GB** so iOS doesn't terminate the app for exceeding RAM limits).
2. Open the Apple **Files** app and place the `.gguf` file inside Z.Ai's **Documents** folder (`On My iPhone → Z.Ai`).
3. Select the model either by tapping the model selector pill at the top of the main chat screen or by opening **Settings → Model → GGUF File** and choosing your file.

### 2. Chat & Manage Conversations
* **Start a conversation:** Type a prompt in the bottom field and tap **Run** (or **Stop** to interrupt generation mid-stream).
* **Multi-thread chats:** Tap **Chats** in the top bar to view saved conversations, tap the compose icon (`📝`) to start a new thread, swipe right or long-press a thread to **Rename** it, or tap the trash icon in the main header to delete the active thread.

### 3. Configure Settings
Open **Settings** in the top-right corner to adjust:
* **Model → GGUF File:** Pick which `.gguf` file from your Z.Ai Documents folder is currently loaded.
* **Behavior & Sampling:**
  * **System Prompt:** Set the assistant's default role or instructions (defaults to *"You are a helpful, direct local assistant."*).
  * **Temperature** *(default `0.70`)*: Controls randomness versus determinism. Lower values (`0.10`–`0.30`) keep responses more focused and predictable; higher values make replies more varied.
  * **Top P** *(default `0.90`)*: Nucleus sampling threshold that restricts token selection to the most probable cumulative candidates.
  * **Max Tokens** *(default `1,024`)*: Caps the maximum length of each generated reply using the `-` / `+` stepper.

### 4. Best Practices & What to Expect from Small Local Models
Because Z.Ai runs compact models entirely on-device without internet access or external tools, keeping prompts aligned with what small models do best makes a big difference:

* **Where small `.gguf` models shine:** Summarizing or rewriting text you paste into the chat, drafting emails/notes, brainstorming, explaining common concepts, and generating short code snippets or structured Markdown.
* **Where they struggle (and may hallucinate):** Exact distances, real-time facts, current locations, obscure trivia, and multi-step arithmetic. The model predicts likely text rather than querying a search engine or calculator, so it will often guess confidently instead of saying *"I don't know."*
* **Tips for better results:**
  * Paste relevant facts or context directly into your prompt rather than relying on memory from training weights.
  * Lower **Temperature** (`0.10`–`0.30`) in **Settings** when you want stricter, less imaginative answers.
  * Increase **Max Tokens** if long explanations or code blocks cut off early, or lower it for faster, concise replies.
