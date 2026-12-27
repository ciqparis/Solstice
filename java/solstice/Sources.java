package solstice;
import net.minecraft.resources.Identifier;
import java.io.*;
import java.nio.charset.StandardCharsets;

public final class Sources {
    public static final Identifier ID=Identifier.parse("solstice:world");
    public static String read(String name){
        try(var in=Sources.class.getResourceAsStream("/solstice/"+name)){
            if(in==null)throw new FileNotFoundException(name);
            return new String(in.readAllBytes(),StandardCharsets.UTF_8);
        }catch(IOException e){throw new UncheckedIOException(e);}
    }
    private static final String COMMON=read("globals.glsl")+"\n"+read("sky.glsl").replace("// CLOUDS",read("clouds.glsl"))+"\n";
    private static final String SWELL=read("swell.glsl")+"\n";
    private static final String WATER=SWELL+read("air.glsl")+"\n"+read("shadow.glsl")+"\n"+read("waves.glsl")+"\n";
    private static String terrainFog(String source){
        String marker="float fogValue = max(environmentalValue, renderDistanceValue);";
        return source.replace(marker,
            "if(solSun.w>.5 && solOrigin.z<.5 && solClimate.z>512. && solClimate.w<.5) "
            +"environmentalValue*=1.-.78*smoothstep(.0,.45,solAir.x);\n    "+marker);
    }
    public static String patch(String id,boolean vertex,String source){
        if(id.equals("solstice:scatter") || id.equals("solstice:shafts") || id.equals("solstice:penumbra") || id.equals("solstice:world") || id.equals("solstice:finish") || id.equals("solstice:bloom") || id.equals("solstice:weather")
                || id.equals("solstice:resolve") || id.equals("solstice:reduce") || id.equals("solstice:meter")){
            String sourceText=read(id.substring(9)+".fsh").replace("// SOLSTICE",COMMON);
            return sourceText.replace("// COLOR",read("color.glsl")).replace("// GRADING",read("grading.glsl")).replace("// WATER",WATER).replace("// INDIRECT",read("indirect.glsl")).replace("// MEDIUM",read("medium.glsl"));
        }
        if(source==null)return null;
        String link=" vec3 solsticeRel;\nlayout(location=6) "+(vertex?"out":"in")+" vec2 solsticeLight;\nlayout(location=7) "+(vertex?"out":"in")+" float solThin;\n";
        if(id.equals("sodium:blocks/block_layer_opaque")){
            if(vertex)return source.replace("void main() {",read("globals.glsl")+"\nlayout(location=5) out"+link+SWELL+read("vertex.glsl")+"\nvoid main() {")
                .replace("v_FragDistance = getFragDistance(position);",
                 "solVertex(_vert_tex_diffuse_coord+_vert_tex_diffuse_coord_bias*u_TexCoordShrink,position);\n    solsticeRel=position; solsticeLight=_vert_tex_light_coord;\n    v_FragDistance = getFragDistance(position);");
            return terrainFog(source).replace("#include <sodium:globals.glsl>",
                "#include <sodium:globals.glsl>\n"+COMMON)
                .replace("void main() {","\nlayout(location=5) in"+link+WATER+
                 (read("lamps.glsl")+"\n"+read("terrain.glsl")).replace("texCoord0","v_TexCoord")+"\nvoid main() {")
                .replace("u_UseRGSS ?", "(u_UseRGSS && (solSun.w<.5 || solDetail.x<.001)) ?")
                .replace("color *= v_Color;","color *= v_Color;\n    if(solSun.w>0.5) color=solSurface(color);");
        }
        if(!id.equals("minecraft:core/terrain"))return source;
        if(vertex)return source.replace("void main() {","layout(location=5) out"+link+SWELL+read("vertex.glsl")+"\nvoid main() {")
            .replace("#include <minecraft:globals.glsl>",read("globals.glsl"))
            .replace("gl_Position =", "solVertex(vertexData.UV0,pos); solsticeRel=pos;\n    solsticeLight=vertexData.UV2;\n    gl_Position =");
        return terrainFog(source).replace("#include <minecraft:globals.glsl>",COMMON)
            .replace("void main() {","layout(location=5) in"+link+WATER+(read("lamps.glsl")+"\n"+read("terrain.glsl"))+"\nvoid main() {")
            .replace("UseRgss == 1 ?", "(UseRgss == 1 && (solSun.w<.5 || solDetail.x<.001)) ?")
            .replace("#ifdef ALPHA_CUTOUT","if(solSun.w>0.5) color=solSurface(color);\n    #ifdef ALPHA_CUTOUT");
    }
}
