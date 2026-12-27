package solstice;

/** A single accumulation value for the current Overworld session.
 * The column survey decides where it can be seen, even after rain stops. */
public final class WetGround {
    private WetGround(){}
    public static float tick(float water,float rain,int drying){
        if(rain>water)return Math.min(rain,water+rain/150f);
        if(drying==0)return rain;
        return Math.max(rain,water-(1f-rain)/(40f*drying));
    }
}
