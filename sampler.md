# Samplers, Textures, Problems and Solutions
Problem: I want to easily swap between textures when drawing and do as few draw calls as possible.

Solutions:

## Sampler Array
Bind several samplers and pass all of them to the fragment shader
Pros:
    Simple
    Quick
    No switching
Cons:
    Limits to 16 GPUTextures because of SDL

## Texture Atlas
Bind a single texture, which has all the possible sprites on it.
Pros:
    Really quick and easy to implement
Cons:
    Annoying to create the atlas
    Slow to develop (Have to recreate the atlas every time)

## Texture Array
Bind an array of textures that you can access all of at runtime
Pros:
    Powerfull
    Unbounded
Cons:
    All textures must have same size and format
    Have to create texture array (can be done at runtime)

## Multi-pass
Sort by texture and then do a seperate draw call for each texture
Pros:
    Unlimited number of textures
    Easy to implement and develop with
Cons:
    Seperate draw call for each texture

## Multi-pass Sampler Array
Sort by texture and do batched draw calls using 16 different textures
Pros:
    Best of Sample Array and Multi Pass
    Decent Performance
Cons:
    Still multiple draws
    More complex to code and reason about

# To Explore
## Bindless Textures
Pros:
    Practically unlimited textures
    Single draw
    No texture-unit limits
Cons:
    Vendor/API support varies
    More advanced
    Array of Atlases

## Multiple atlases + atlas index.
Pros:
    Scales beyond one atlas
    Fewer restrictions than arrays
Cons:
    More management

## Virtual Texture / Sparse Texture
Mosty for huge worlds.
Pros:
    Massive texture sets
Cons:
    Overkill for sprites
