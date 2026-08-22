package Bean;

import Entity.Manageproduct;
import client.adminClient;
import java.util.Collection;
import jakarta.annotation.ManagedBean;
import jakarta.inject.Named;
import jakarta.enterprise.context.RequestScoped;
import jakarta.faces.annotation.ManagedProperty;
import jakarta.ws.rs.core.GenericType;
import jakarta.ws.rs.core.Response;


@Named(value = "collectionCDI")
@RequestScoped
public class CollectionCDI {

    Response rs;
    adminClient ad;
    
   
    GenericType<Collection<Manageproduct>>  gproduct;
    public CollectionCDI() {
        gproduct = new GenericType<Collection<Manageproduct>>(){};
    }
    
    public Manageproduct getAllProductsByid(String id){
        GenericType<Manageproduct> pro = new GenericType<Manageproduct>(){};
        return ad.getProductById(Response.class, id).readEntity(pro);
    }
    
   
    
    
}
